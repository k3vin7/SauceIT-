extends SceneTree

## Bake the sauce once for all Hiccup puddles. RGB is the stew, alpha stores
## local relief for the moving oil highlights. The shot fits in one tile.
const SIZE := 512
const DEST := "res://assets/enemies/Stage3_Hiccup/TexasRed.res"
const BEEF := [Color("782415"), Color("953419"), Color("872717"), Color("a14220")]
var sauce := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()


func _initialize() -> void:
	rng.seed = 7795
	noise.seed = 302
	noise.frequency = .016
	noise.fractal_octaves = 3
	for y in SIZE:
		for x in SIZE:
			var gravy := noise.get_noise_2d(x, y)
			var oil := noise.get_noise_2d(x * 2.8, y * 2.8)
			var grit := noise.get_noise_2d(x * 11., y * 11.)
			var red := Color("931d0d").lerp(Color("d53b0f"), smoothstep(-.48, .46, gravy + oil * .44))
			var fat := smoothstep(.24, .42, oil + gravy * .31 + grit * .13)
			red = red.lerp(Color("f96715"), fat * .89)
			red *= 1. + grit * .19
			red.a = .36 + .055 * gravy + .08 * oil + .03 * grit + .02 * fat
			sauce.set_pixel(x, y, red)
	# Uneven clusters of braised meat with browned sides and smaller crumbs.
	for i in 295:
		var center := Vector2(rng.randf(), rng.randf()) * SIZE
		var size := rng.randf_range(4., 13.)
		var meat: Color = BEEF[rng.randi_range(0, BEEF.size() - 1)]
		for j in rng.randi_range(3, 7):
			var offset := Vector2.from_angle(rng.randf() * TAU) * size * rng.randf()
			_dab(center + offset, size * rng.randf_range(.32, .94), meat, .44)
	for i in 1200:
		var p := Vector2(rng.randf(), rng.randf()) * SIZE
		var c := Color("661b0d") if i % 3 else Color("ef4811")
		if i % 16 == 0:
			c = Color("ffaf50")
		_dab(p, rng.randf_range(1.2, 3.9), c, .16)
	sauce.generate_mipmaps()
	var texture := ImageTexture.create_from_image(sauce)
	var result := ResourceSaver.save(texture, DEST, ResourceSaver.FLAG_COMPRESS)
	if "--preview" in OS.get_cmdline_user_args():
		sauce.clear_mipmaps()
		sauce.convert(Image.FORMAT_RGB8)
		sauce.save_png("res://.godot/texas-red-preview.png")
	quit(result)


func _dab(at: Vector2, radius: float, color: Color, height: float) -> void:
	var edge := ceili(radius * 1.45)
	var axis := Vector2.from_angle(rng.randf() * TAU)
	var aspect := rng.randf_range(1., 1.8)
	var tint := rng.randf_range(.83, 1.20)
	for y in range(maxi(0, int(at.y) - edge), mini(SIZE, int(at.y) + edge)):
		for x in range(maxi(0, int(at.x) - edge), mini(SIZE, int(at.x) + edge)):
			var pt := (Vector2(x, y) - at) / radius
			var u := absf(pt.dot(axis))
			var v := absf(pt.cross(axis)) * aspect
			var grain := noise.get_noise_2d(x * 11., y * 11.)
			var d := maxf(u, v) + .32 * minf(u, v) + grain * .34
			if d > 1.23:
				continue
			var under := sauce.get_pixel(x, y)
			var top := 1. - smoothstep(.55, 1.08, d)
			var side := .64 + top * .43 - pt.y * .12 + grain * .42
			var shade := color * tint * side
			shade.a = .35 + height * clampf(1. - d * .84 + grain * .19, 0., 1.)
			sauce.set_pixel(x, y, under.lerp(shade, 1. - smoothstep(.82, 1.23, d)))
