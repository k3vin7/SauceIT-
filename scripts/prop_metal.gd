extends RefCounted
## Opaque metal slots on props. Keep the original pigment, and leave glass,
## rubber, cloth and lit indicators with their own materials.
const SHADER := preload("res://assets/cartoon/prop_metal.gdshader")
# A fairground batch stores its surface kind in the vertex alpha byte.
const FAIR_METAL := 25.0 / 255.0


static func solid(tint: Color, strength := 1.0) -> ShaderMaterial:
	var finish := ShaderMaterial.new()
	finish.shader = SHADER
	finish.set_shader_parameter("base_color", tint)
	finish.set_shader_parameter("strength", strength)
	return finish


static func from_surface(source: BaseMaterial3D) -> ShaderMaterial:
	var finish := solid(source.albedo_color)
	finish.resource_name = source.resource_name + " (Metal)"
	finish.set_shader_parameter("base_texture", source.albedo_texture)
	finish.set_shader_parameter("vertex_tint", source.vertex_color_use_as_albedo)
	return finish
