shader_type canvas_item;
// Постобработка галлюцинаций: хроматическая аберрация, мягкие волны, виньетка,
// лёгкий цветовой сдвиг. Интенсивность 0..1 приходит из HallucinationManager.
// На низких настройках HUD просто не показывает этот слой (post_process_enabled).

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;

void fragment() {
    vec2 uv = SCREEN_UV;
    float t = TIME * 1.35;
    vec2 wave = vec2(
        sin(uv.y * 20.0 + t * 2.1) * 0.004,
        cos(uv.x * 16.0 - t * 1.7) * 0.004
    ) * intensity;
    float ca = 0.007 * intensity;
    vec3 col;
    col.r = texture(screen_texture, uv + wave + vec2(ca, 0.0)).r;
    col.g = texture(screen_texture, uv + wave).g;
    col.b = texture(screen_texture, uv + wave - vec2(ca, ca * 0.6)).b;
    // Лёгкий сдвиг каналов в сторону «чужого» цвета.
    col = mix(col, col.gbr, intensity * 0.16);
    float dist = length(uv - vec2(0.5, 0.46));
    float vig = smoothstep(0.95, 0.32, dist * (1.25 + intensity * 0.45));
    col *= mix(1.0, vig, 0.25 + 0.5 * intensity);
    // Пульсация яркости на высокой шизе.
    col *= 1.0 + sin(t * 2.7) * 0.035 * intensity * intensity;
    COLOR = vec4(col, 1.0);
}
