extends SceneTree
## Run after assets/fonts/FairLettering/build.py. Keep one compressed face in
## the game without importing a second copy of the intermediate TTF.
const FILE := "res://assets/fonts/FairLettering/SauceFair.res"


func _initialize() -> void:
	var face := FontFile.new()
	var path := ProjectSettings.globalize_path("res://../outputs/texas_signs/SauceFair.ttf")
	if face.load_dynamic_font(path) != OK:
		push_error("Build the display lettering first.")
		quit(1)
		return
	# System fallback is a property of the primary RID, including for
	# glyphs that the other font in a FontVariation doesn't contain.
	face.allow_system_fallback = true
	face.hinting = TextServer.HINTING_NONE
	face.generate_mipmaps = true
	var err := ResourceSaver.save(face, FILE, ResourceSaver.FLAG_COMPRESS)
	print("Fair lettering: ", face.get_supported_chars().length(), " glyphs. ", error_string(err))
	quit(err)
