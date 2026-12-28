shader_type spatial;
render_mode unshaded, cull_disabled;

#include "res://assets/cartoon/prop_metal.gdshaderinc"

varying flat int hardware;

void vertex() {
	// Bathhouse iron, steel, silver, chrome and brass. Vending machine trim.
	int key = prop_swatch(COLOR.rgb);
	hardware = int(key == 0x081014 || key == 0x37555e || key == 0x86a9a9 ||
		key == 0xcbe2da || key == 0xad5411 || key == 0x37504c);
}

// Flat faces, one vertex-colour batch. Keep the glazed ceramic and warm timber
// readable even on the office's unlit side of the wall.
void fragment() {
	vec3 normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.)).xyz);
	vec3 color = pow(max(COLOR.rgb,vec3(.0001)),vec3(1./2.2));
	float light = dot(normal, normalize(vec3(.74,.89,.34)));
	float shade = .76 + .096*step(-.54,light) + .088*step(.045,light) + .094*step(.56,light);
	if (color.r > .99 && color.g > .94 && color.b < .81) shade = 1.04;
	if (hardware == 1) {
		color = prop_metal(color, normal, dot(NORMAL, VIEW));
	}
	color *= shade;
	ALBEDO = OUTPUT_IS_SRGB ? color : pow(color,vec3(2.2));
}
