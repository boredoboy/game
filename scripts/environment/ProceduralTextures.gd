class_name ProceduralTextures
extends RefCounted
## Процедурные текстуры кодом: бетон, штукатурка, обои, линолеум, асфальт, земля.
## Низкое разрешение 128px, Bilinear-фильтр в материале WorldBuilder.

static func _noise_image(size: int, base: Color, variation: float, seed_value: int, block: int = 4) -> ImageTexture:
    var img := Image.create(size, size, false, Image.FORMAT_RGB8)
    var rng := RandomNumberGenerator.new()
    rng.seed = seed_value
    var grid_w := size / block + 2
    var grid: Array[float] = []
    grid.resize(grid_w * grid_w)
    for i in grid.size():
        grid[i] = rng.randf_range(-1.0, 1.0)
    for y in size:
        for x in size:
            var gx := float(x) / float(block)
            var gy := float(y) / float(block)
            var x0 := int(floor(gx))
            var y0 := int(floor(gy))
            var fx := gx - float(x0)
            var fy := gy - float(y0)
            var v00 := grid[y0 * grid_w + x0]
            var v10 := grid[y0 * grid_w + mini(x0 + 1, grid_w - 1)]
            var v01 := grid[mini(y0 + 1, grid_w - 1) * grid_w + x0]
            var v11 := grid[mini(y0 + 1, grid_w - 1) * grid_w + mini(x0 + 1, grid_w - 1)]
            var value := lerpf(lerpf(v00, v10, fx), lerpf(v01, v11, fx), fy)
            var speckle := rng.randf_range(-0.25, 0.25) * 0.35
            var c := base.lightened(clampf(value * variation + speckle, -0.6, 0.6) * 0.5) if value >= 0.0 else base.darkened(clampf(-value * variation, 0.0, 0.6) * 0.5)
            img.set_pixel(x, y, c)
    return ImageTexture.create_from_image(img)


static func concrete(seed_value: int = 3) -> ImageTexture:
    return _noise_image(128, Color(0.52, 0.53, 0.55), 0.5, seed_value, 5)


static func plaster(seed_value: int = 5) -> ImageTexture:
    return _noise_image(128, Color(0.68, 0.63, 0.55), 0.35, seed_value, 7)


static func asphalt(seed_value: int = 7) -> ImageTexture:
    return _noise_image(128, Color(0.16, 0.17, 0.19), 0.4, seed_value, 3)


static func wet_ground(seed_value: int = 9) -> ImageTexture:
    return _noise_image(128, Color(0.2, 0.19, 0.16), 0.55, seed_value, 6)


static func wallpaper(color_a: Color, color_b: Color) -> ImageTexture:
    var size := 128
    var img := Image.create(size, size, false, Image.FORMAT_RGB8)
    var rng := RandomNumberGenerator.new()
    rng.seed = 17
    for y in size:
        for x in size:
            var stripe := (x / 16) % 2 == 0
            var pattern := int(absf(sin(float(x) * 0.7) + sin(float(y) * 0.22))) % 3 == 0
            var c := color_a if stripe else color_b
            if pattern:
                c = c.darkened(0.12)
            c = c.lerp(Color(0.45, 0.42, 0.36), rng.randf_range(0.0, 0.12))
            img.set_pixel(x, y, c)
    return ImageTexture.create_from_image(img)


static func linoleum() -> ImageTexture:
    var size := 128
    var img := Image.create(size, size, false, Image.FORMAT_RGB8)
    var rng := RandomNumberGenerator.new()
    rng.seed = 23
    for y in size:
        for x in size:
            var tile := ((x / 32) + (y / 32)) % 2 == 0
            var c := Color(0.48, 0.38, 0.26) if tile else Color(0.42, 0.33, 0.23)
            c = c.lerp(Color(0.3, 0.28, 0.24), rng.randf_range(0.0, 0.3))
            if x % 32 == 0 or y % 32 == 0:
                c = c.darkened(0.35)
            img.set_pixel(x, y, c)
    return ImageTexture.create_from_image(img)


static func wood_planks() -> ImageTexture:
    var size := 128
    var img := Image.create(size, size, false, Image.FORMAT_RGB8)
    var rng := RandomNumberGenerator.new()
    rng.seed = 31
    for y in size:
        for x in size:
            var plank := int(y / 21)
            var shade := 0.85 + 0.15 * sin(float(x) * 0.35 + float(plank) * 2.0) + rng.randf_range(-0.06, 0.06)
            var c := Color(0.45 * shade, 0.32 * shade, 0.2 * shade)
            if y % 21 == 0:
                c = c.darkened(0.4)
            img.set_pixel(x, y, c)
    return ImageTexture.create_from_image(img)
