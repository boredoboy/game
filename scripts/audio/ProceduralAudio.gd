class_name ProceduralAudio
extends RefCounted
## Синтез всех звуков кодом (AudioStreamWAV, 16-bit, 22050 Гц).
## Внешние аудиофайлы не требуются: шаги, скрипы, домофон, кот, шипение роутера,
## взрыв KCAS и адаптивные музыкальные подложки генерируются здесь.

const SAMPLE_RATE: int = 22050


static func _finish_stream(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
    var bytes := PackedByteArray()
    bytes.resize(samples.size() * 2)
    for i in samples.size():
        var v := clampf(samples[i], -1.0, 1.0)
        bytes.encode_s16(i * 2, int(v * 32000.0))
    var stream := AudioStreamWAV.new()
    stream.format = AudioStreamWAV.FORMAT_16_BITS
    stream.mix_rate = SAMPLE_RATE
    stream.stereo = false
    stream.data = bytes
    if loop:
        stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
        stream.loop_begin = 0
        stream.loop_end = samples.size()
    return stream


static func _wave_value(kind: String, phase: float, rng: RandomNumberGenerator) -> float:
    match kind:
        "square":
            return 0.6 if fmod(phase, TAU) < PI else -0.6
        "saw":
            return fmod(phase, TAU) / PI - 1.0
        "noise":
            return rng.randf_range(-1.0, 1.0)
        _:
            return sin(phase)


static func make_tone(freq_start: float, freq_end: float, duration: float, volume: float = 0.5, kind: String = "sine", noise_mix: float = 0.0, smoothing: float = 0.0, seed_value: int = 7) -> AudioStreamWAV:
    var count := int(SAMPLE_RATE * duration)
    var samples := PackedFloat32Array()
    samples.resize(count)
    var rng := RandomNumberGenerator.new()
    rng.seed = seed_value
    var phase := 0.0
    var filtered := 0.0
    for i in count:
        var t := float(i) / float(maxi(count, 1))
        var freq := lerpf(freq_start, freq_end, t)
        phase += TAU * freq / float(SAMPLE_RATE)
        var env_attack := clampf(float(i) / (0.01 * SAMPLE_RATE), 0.0, 1.0)
        var env_release := 1.0
        var tail_start := int(0.82 * count)
        if i > tail_start:
            env_release = 1.0 - float(i - tail_start) / float(maxi(count - tail_start, 1))
        var env := env_attack * clampf(env_release, 0.0, 1.0)
        var value := _wave_value(kind, phase, rng) * (1.0 - noise_mix) + rng.randf_range(-1.0, 1.0) * noise_mix
        if smoothing > 0.0:
            filtered = lerpf(filtered, value, clampf(1.0 - smoothing, 0.02, 1.0))
            value = filtered
        samples[i] = value * env * volume
    return _finish_stream(samples)


static func make_noise(duration: float, volume: float = 0.5, smoothing: float = 0.5, bumps: int = 1, seed_value: int = 11) -> AudioStreamWAV:
    var count := int(SAMPLE_RATE * duration)
    var samples := PackedFloat32Array()
    samples.resize(count)
    var rng := RandomNumberGenerator.new()
    rng.seed = seed_value
    var filtered := 0.0
    for i in count:
        var t := float(i) / float(maxi(count, 1))
        var bump_env := pow(sin(PI * clampf(t * float(bumps), 0.0, 1.0)), 0.7) if bumps > 1 else sin(PI * t)
        var raw := rng.randf_range(-1.0, 1.0)
        filtered = lerpf(filtered, raw, clampf(1.0 - smoothing, 0.03, 1.0))
        samples[i] = filtered * bump_env * volume
    return _finish_stream(samples)


static func make_pattern(notes: Array, note_duration: float, volume: float = 0.4, kind: String = "sine") -> AudioStreamWAV:
    var per_note := int(SAMPLE_RATE * note_duration)
    var samples := PackedFloat32Array()
    samples.resize(per_note * maxi(notes.size(), 1))
    var rng := RandomNumberGenerator.new()
    rng.seed = 99
    var idx := 0
    for note in notes:
        var freq := float(note)
        var phase := 0.0
        for i in per_note:
            if freq > 0.0:
                phase += TAU * freq / float(SAMPLE_RATE)
            var local_t := float(i) / float(maxi(per_note, 1))
            var env := sin(PI * local_t)
            samples[idx] = _wave_value(kind, phase, rng) * env * volume
            idx += 1
    return _finish_stream(samples)


static func make_meow() -> AudioStreamWAV:
    var duration := 0.45
    var count := int(SAMPLE_RATE * duration)
    var samples := PackedFloat32Array()
    samples.resize(count)
    var phase := 0.0
    for i in count:
        var t := float(i) / float(count)
        var freq := 520.0 + sin(t * PI) * 420.0 - t * 120.0
        phase += TAU * freq / float(SAMPLE_RATE)
        var env := sin(PI * t)
        var vibrato := 1.0 + 0.06 * sin(TAU * 18.0 * t)
        samples[i] = (sin(phase) * 0.75 + sin(phase * 2.0) * 0.18) * env * vibrato * 0.5
    return _finish_stream(samples)


static func make_pad_loop(chord: Array, duration: float = 12.0, volume: float = 0.22) -> AudioStreamWAV:
    var count := int(SAMPLE_RATE * duration)
    var samples := PackedFloat32Array()
    samples.resize(count)
    for i in count:
        var t := float(i) / float(SAMPLE_RATE)
        var tremolo := 0.85 + 0.15 * sin(TAU * 0.11 * t)
        var crossfade_loop := 1.0 - 0.35 * absf(sin(PI * t / duration))
        var value := 0.0
        for j in chord.size():
            var freq := float(chord[j])
            value += sin(TAU * freq * t + float(j) * 0.7) / float(maxi(chord.size(), 1))
            value += sin(TAU * freq * 2.0 * t) * 0.12 / float(maxi(chord.size(), 1))
        samples[i] = value * tremolo * crossfade_loop * volume
    return _finish_stream(samples, true)


static func named_stream(stream_name: String) -> AudioStreamWAV:
    match stream_name:
        "ui_click":
            return make_tone(840.0, 620.0, 0.07, 0.35, "sine")
        "pickup":
            return make_pattern([523.0, 784.0], 0.07, 0.4)
        "drop":
            return make_tone(320.0, 110.0, 0.12, 0.5, "sine", 0.25)
        "door_creak":
            return make_tone(85.0, 210.0, 0.75, 0.22, "saw", 0.15, 0.55, 21)
        "door_close":
            return make_noise(0.14, 0.7, 0.35, 1, 31)
        "knock":
            return make_tone(150.0, 70.0, 0.18, 0.8, "sine", 0.3, 0.2, 41)
        "phone_beep":
            return make_pattern([880.0, 880.0, 0.0, 660.0], 0.09, 0.35, "square")
        "phone_ring":
            return make_pattern([700.0, 700.0, 700.0, 0.0, 700.0, 700.0, 700.0], 0.11, 0.3, "square")
        "cash":
            return make_noise(0.3, 0.5, 0.12, 4, 55)
        "alarm":
            return make_tone(650.0, 950.0, 0.5, 0.45, "saw", 0.05)
        "meow":
            return make_meow()
        "whisper":
            return make_noise(0.9, 0.28, 0.78, 5, 77)
        "explosion":
            return make_noise(1.1, 1.0, 0.45, 1, 101)
        "heartbeat":
            return make_pattern([55.0, 0.0, 55.0, 0.0], 0.16, 0.9)
        "router_static":
            return make_noise(0.16, 0.22, 0.06, 3, 121)
        "microwave_hum":
            return make_tone(118.0, 122.0, 0.5, 0.3, "square", 0.2)
        "pc_boot":
            return make_pattern([262.0, 330.0, 392.0, 523.0, 659.0], 0.16, 0.35)
        "tablet_beep":
            return make_pattern([990.0, 770.0, 990.0], 0.08, 0.3, "square")
        "success":
            return make_pattern([392.0, 523.0, 659.0, 784.0], 0.13, 0.4)
        "fail":
            return make_pattern([392.0, 330.0, 262.0, 196.0], 0.16, 0.4)
        "jammer":
            return make_noise(0.4, 0.35, 0.08, 2, 131)
        "lift_ding":
            return make_tone(740.0, 740.0, 0.35, 0.35, "sine")
        "flush":
            return make_noise(0.9, 0.45, 0.4, 1, 141)
        "tv_static":
            return make_noise(0.6, 0.25, 0.15, 1, 151)
        "radio_on":
            return make_pattern([440.0, 550.0, 660.0], 0.09, 0.3, "saw")
        "step_concrete":
            return make_noise(0.09, 0.5, 0.45, 1, 201)
        "step_wood":
            return make_tone(180.0, 90.0, 0.1, 0.55, "sine", 0.35, 0.3, 211)
        "step_linoleum":
            return make_noise(0.08, 0.38, 0.3, 1, 221)
        "step_tile":
            return make_noise(0.09, 0.45, 0.18, 1, 231)
        "step_asphalt":
            return make_noise(0.1, 0.42, 0.5, 1, 241)
        "step_grass":
            return make_noise(0.12, 0.3, 0.65, 1, 251)
        "step_metal":
            return make_tone(420.0, 260.0, 0.1, 0.4, "sine", 0.2, 0.1, 261)
        "sam_step":
            return make_noise(0.1, 0.55, 0.5, 1, 301)
        "cat_step":
            return make_noise(0.05, 0.2, 0.4, 1, 311)
        "music_calm":
            return make_pad_loop([110.0, 164.81, 220.0, 261.63], 14.0, 0.2)
        "music_tense":
            return make_pad_loop([110.0, 116.54, 220.0, 233.08, 329.63], 10.0, 0.24)
        "ambience_wind":
            return make_noise(6.0, 0.16, 0.93, 1, 401)
        "vent_hum":
            return make_tone(95.0, 98.0, 5.0, 0.08, "sine", 0.15)
        _:
            return make_tone(440.0, 440.0, 0.1, 0.3)
