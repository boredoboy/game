#!/usr/bin/env python3
"""Bounded Kaggle Kernel batch controller. Kaggle execution itself is always finite.

The API token is only inherited by Kaggle CLI subprocesses; never print or persist it.
"""
from __future__ import annotations

import argparse
import csv
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path


def run_cli(args: list[str], *, capture: bool = True) -> subprocess.CompletedProcess[str]:
    try:
        child_env = os.environ.copy()
        if len(args) >= 2 and args[1] == "push":
            child_env["VERBOSE"] = "true" # temporary API detail for 400 debugging; redacted below
        result = subprocess.run(
            ["kaggle", *args],
            check=False,
            text=True,
            capture_output=capture,
            timeout=180,
            env=child_env,
        )
    except subprocess.TimeoutExpired as exc:
        raise RuntimeError(f"Kaggle CLI request timed out ({args[0]}).") from exc
    if result.returncode:
        # Kaggle CLI errors are useful for metadata/API debugging, but may echo a token prefix.
        # Redact both the injected secret and common credential representations before reporting.
        stderr = result.stderr or ""
        token = os.environ.get("KAGGLE_API_TOKEN", "")
        if token:
            stderr = stderr.replace(token, "[REDACTED]")
        stderr = re.sub(r"(?i)KGAT_[A-Za-z0-9_-]+", "[REDACTED_TOKEN]", stderr)
        stderr = re.sub(r"(?i)Bearer\s+\S+", "Bearer [REDACTED]", stderr)
        stderr = re.sub(r"(?i)(authorization|api[_ -]?token|password|secret)(\s*[:=]\s*)\S+", r"\1\2[REDACTED]", stderr)
        safe_lines = [line.strip() for line in stderr.splitlines() if line.strip()]
        safe_diagnostic = " | ".join(safe_lines)[-700:]
        safe_operation = " ".join(args[:2])
        raise RuntimeError(f"Kaggle CLI request failed ({safe_operation}, exit={result.returncode}); {safe_diagnostic or 'no safe diagnostic available'}")
    return result


def discover_owner() -> str:
    response = run_cli(["kernels", "list", "--mine", "--page-size", "1", "--csv"])
    rows = list(csv.DictReader(response.stdout.splitlines()))
    if not rows:
        raise RuntimeError(
            "Authenticated, but Kaggle returned no owned kernels. A Kaggle username/owner slug is required to submit a notebook."
        )
    ref = str(rows[0].get("ref", ""))
    owner = ref.split("/", 1)[0] if "/" in ref else ""
    if not owner or not re.fullmatch(r"[A-Za-z0-9_-]+", owner):
        raise RuntimeError("Could not derive the Kaggle account slug from the authenticated owned-kernel list.")
    return owner


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--template", required=True, type=Path)
    parser.add_argument("--slug", required=True)
    parser.add_argument("--gpu", action="store_true")
    parser.add_argument("--existing-ref", default="", help="Resume collection for an already-submitted Kaggle kernel")
    parser.add_argument("--timeout-minutes", type=int, default=20)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()

    if not os.environ.get("KAGGLE_API_TOKEN"):
        raise RuntimeError("KAGGLE_API_TOKEN is unavailable in this workflow context.")
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]{2,49}", args.slug):
        raise RuntimeError("Invalid notebook slug.")
    if args.existing_ref:
        if not re.fullmatch(r"[A-Za-z0-9_-]+/[a-z0-9][a-z0-9-]{2,49}", args.existing_ref):
            raise RuntimeError("Invalid existing kernel reference.")
        ref = args.existing_ref
        print(f"Resuming status/output collection for {ref}; no new notebook will be submitted.")
    else:
        owner = discover_owner()
        ref = f"{owner}/{args.slug}"
        print(f"Authenticated Kaggle owner discovered; submitting {ref} (GPU={args.gpu}).")

        with tempfile.TemporaryDirectory(prefix="altman-kaggle-") as temp:
            work = Path(temp) / "kernel"
            shutil.copytree(args.template, work)
            metadata_path = work / "kernel-metadata.json"
            metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
            metadata["id"] = ref
            # Kaggle derives a slug from title and may reject a different explicit id.
            metadata["title"] = args.slug
            metadata["enable_gpu"] = bool(args.gpu)
            metadata["enable_tpu"] = False
            metadata_path.write_text(json.dumps(metadata, indent=2) + "\n", encoding="utf-8")
            result = run_cli(["kernels", "push", "--path", str(work)])
            # Kaggle prints the submitted version URL; it does not contain credentials.
            for line in result.stdout.splitlines():
                if "successfully pushed" in line.lower() or "please check progress at" in line.lower():
                    print(line[:500])

    # Poll externally in GitHub Actions with a hard time bound. The Kaggle notebook
    # contains no waits and exits immediately after producing its manifest.
    deadline = time.monotonic() + max(2, args.timeout_minutes) * 60
    status = "unknown"
    while time.monotonic() < deadline:
        response = run_cli(["kernels", "status", ref])
        match = re.search(r'has status\s+["\']([^"\']+)', response.stdout, re.IGNORECASE)
        status = match.group(1).strip().lower() if match else response.stdout.strip().lower()[-80:]
        normalized_status = status.rsplit(".", 1)[-1].strip()
        print(f"KAGGLE_KERNEL_STATUS={status}")
        if normalized_status in {"complete", "completed", "success", "succeeded"}:
            status = normalized_status
            break
        if normalized_status in {"error", "failed", "cancelled", "canceled"}:
            # Notebook logs contain only the worker output; include a short tail for actionable diagnosis.
            logs = run_cli(["kernels", "logs", ref])
            try:
                log_rows = json.loads(logs.stdout)
                log_text = "\n".join(str(row.get("data", "")) for row in log_rows if isinstance(row, dict))
            except (json.JSONDecodeError, TypeError):
                log_text = logs.stdout
            safe_tail = " | ".join(line.strip() for line in log_text.splitlines() if line.strip())[-1800:]
            raise RuntimeError(f"Kaggle kernel ended with status={normalized_status}; worker log tail: {safe_tail or 'empty'}")
        time.sleep(30)
    else:
        raise RuntimeError(f"Kaggle kernel exceeded bounded wait ({args.timeout_minutes} minutes); last status={status}.")

    args.output.mkdir(parents=True, exist_ok=True)
    run_cli(["kernels", "output", ref, "--path", str(args.output)])
    result_file = args.output / "asset_factory_smoke.json"
    if not result_file.is_file():
        found = sorted(str(p.name) for p in args.output.rglob("*") if p.is_file())
        raise RuntimeError(f"Expected smoke manifest missing. Downloaded files: {found[:20]}")
    result_data = json.loads(result_file.read_text(encoding="utf-8"))
    expected_worker = "gpu-smoke" if args.gpu else "cpu-smoke"
    if result_data.get("worker") != expected_worker:
        raise RuntimeError("Smoke output worker marker does not match the requested worker.")
    if not result_data.get("logical_cpu_count"):
        raise RuntimeError("Smoke output is missing runtime CPU inventory.")
    if expected_worker == "cpu-smoke" and result_data.get("asset_factory"):
        model_path = args.output / "refrigerator.glb"
        if not model_path.is_file() or model_path.stat().st_size < 1024:
            raise RuntimeError("Asset worker manifest exists but the GLB is missing or implausibly small.")
        result_data["glb_bytes"] = model_path.stat().st_size
        preview_path = args.output / "refrigerator_preview.png"
        if not preview_path.is_file() or preview_path.stat().st_size < 3000:
            raise RuntimeError("Asset worker manifest exists but the CPU-rendered preview is missing or implausibly small.")
        result_data["render_bytes"] = preview_path.stat().st_size
    summary = {
        "kernel_ref": ref,
        "status": status,
        "worker": expected_worker,
        "gpu_visible": bool(result_data.get("gpu_visible", False)),
        "hardware": result_data,
    }
    summary_path = args.output / "worker-summary.json"
    summary_path.write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    print("KAGGLE_OUTPUT_VERIFIED=OK")
    print(json.dumps(summary, indent=2))
    gpu_names = ",".join(result_data.get("gpu_devices", [])) or "none"
    print("::notice::KAGGLE_RESULT=verified; worker=%s; logical_cpus=%s; gpu_visible=%s; gpu_devices=%s; duration_s=%s; ref=%s" % (
        expected_worker,
        result_data.get("logical_cpu_count", "unknown"),
        bool(result_data.get("gpu_visible", False)),
        gpu_names,
        result_data.get("duration_seconds", "unknown"),
        ref,
    ))
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        # exception text is authored here and deliberately excludes raw Kaggle stderr.
        safe_message = str(exc).replace("%", "25").replace("\n", " ")[:500]
        print(f"::error::ASSET_WORKER_ERROR: {safe_message}")
        print(f"ASSET_WORKER_ERROR: {safe_message}", file=sys.stderr)
        raise SystemExit(1)
