shader_type spatial;
render_mode unshaded, cull_disabled;

// Office_Vending_build.py leaves 1 mm between the moulded rim and the
// separate foil surface, so an opened drink can stay a single mesh.
uniform float rim = 0.4185;
uniform int sips = 3;
varying float level;

void vertex() {
	level = VERTEX.y;
	if (sips < 3 && VERTEX.y > rim) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	vec3 color = pow(max(COLOR.rgb, vec3(.0001)), vec3(1.0/2.2));
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float l = dot(n, normalize(vec3(.74,.89,.34)));
	float shade = .76 + .096*step(-.54,l) + .088*step(.045,l) + .094*step(.56,l);
	// Light passing through the empty part of the plastic above the milk.
	if (sips < 3 && level > .025 + float(sips) * .123 && color.r > .85 && color.g > .51) {
		color = mix(color, vec3(.965,.978,1.0), .48);
		shade *= .94;
	}
	float gleam = smoothstep(.964,.99, dot(NORMAL, normalize(vec3(-.48,.35,.81))));
	color = mix(color * shade, vec3(1.0), gleam * .27);
	ALBEDO = OUTPUT_IS_SRGB ? color : pow(color,vec3(2.2));
}
