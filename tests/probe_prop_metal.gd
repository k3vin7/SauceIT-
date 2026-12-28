extends SceneTree
## Verify the actual material assignments and their non-metal neighbours.
## ./tools/Invoke-GodotCheck.ps1 -Script res://tests/probe_prop_metal.gd

const Metal := preload("res://scripts/prop_metal.gd")
const Game := preload("res://scripts/mayo_prototype.gd")
const Course := preload("res://scripts/tutorial_course.gd")
const Fence := preload("res://scripts/texas_fair_garden_fence.gd")
const District := preload("res://scripts/texas_fair_promenade.gd")
const Water := preload("res://scripts/texas_waterworks.gd")
const Truck := preload("res://assets/food_booths/food_truck_s1.glb")
var failures: Array[String] = []
var checked := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, note: String) -> void:
	checked += 1
	if not ok:
		failures.append(note)


func _metal(material: Material) -> bool:
	return material is ShaderMaterial and material.shader == Metal.SHADER


func _run() -> void:
	var game := Game.new()
	var vehicle := Truck.instantiate() as Node3D
	game._apply_festival_prop_materials(vehicle)
	var steel := 0
	var other := 0
	for part: MeshInstance3D in vehicle.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(i) as BaseMaterial3D
			if not source:
				continue
			var slot := part.get_active_material(i)
			if source.metallic > 0.0:
				steel += 1
				_check(_metal(slot) and slot.get_shader_parameter("base_color") == source.albedo_color,
					"Food truck lost its steel colour " + source.resource_name)
			else:
				other += 1
				_check(not _metal(slot), "Food truck non-metal slot " + source.resource_name)
	_check(steel >= 2 and other > 0, "Food truck has no mixed material slots")
	var nozzle := game._build_hose_nozzle("TestNozzle")
	var brass := 0
	var rubber := 0
	for part: MeshInstance3D in nozzle.find_children("*", "MeshInstance3D", true, false):
		if _metal(part.material_override):
			brass += 1
		elif part.material_override is StandardMaterial3D:
			rubber += 1
	_check(brass == 2 and rubber == 3, "Hose brass must not spread to the grip or lever")
	nozzle.free()
	vehicle.free()
	game.free()

	var course := Course.new()
	for pigment: Color in [Course.METAL, Course.CHROME, Course.WOOD, Course.LAMP_GREEN]:
		var marked: bool = course._toon(pigment).get_shader_parameter("metal_finish") == true
		_check(marked == (pigment in [Course.METAL, Course.CHROME]), "Tutorial " + pigment.to_html())
	course.free()
	var office := preload("res://maps/command.tscn").instantiate()
	for path: String in ["PartsWorkbench/WrenchHead", "PartsWorkbench/HammerHead", "Safe/Dial",
			"ShowerBooth/Pipe", "RecordBoard/Paper1Line1", "Decor/Sideboard/Body"]:
		var mat := office.get_node(path).get("material") as ShaderMaterial
		var marked: bool = mat != null and mat.get_shader_parameter("metal_finish") == true
		_check(marked == (not path.begins_with("RecordBoard") and not path.begins_with("Decor")),
			"Office finish " + path)
	office.free()

	var panel := Fence._get_panel_mesh()
	var iron := 0
	var stone := 0
	for i in panel.get_surface_count():
		if _metal(panel.surface_get_material(i)):
			iron += 1
		elif panel.surface_get_material(i).resource_name == "Sandstone":
			stone += 1
	_check(iron == 2 and stone == 1, "Garden fence must retain its sandstone base")
	var district := District.new()
	district._build()
	for tint: Color in [District.METAL, District.STEEL, District.OAK, District.LINEN]:
		district.box(Transform3D.IDENTITY, Vector3.ZERO, Vector3.ONE, tint)
		var ink: Color = district._tiles[Vector3i(0, 0, -1)].back()[1]
		_check(is_equal_approx(ink.a, Metal.FAIR_METAL) == (tint in [District.METAL, District.STEEL]),
			"Fair batch " + tint.to_html())
	district.free()
	var fitting := Water.plant_material(true)
	var wheel := Water.plant_material()
	wheel.set_shader_parameter("corrosion", 0.75)
	_check(fitting != wheel and fitting.shader == wheel.shader and fitting.get_shader_parameter("use_tint")
		and fitting.get_shader_parameter("corrosion") != 0.75, "Valve corrosion leaked to another fitting")
	for problem in failures:
		push_error(problem)
	print("PROP_METAL ", checked, " checks, ", failures.size(), " failures")
	quit(0 if failures.is_empty() else 1)
