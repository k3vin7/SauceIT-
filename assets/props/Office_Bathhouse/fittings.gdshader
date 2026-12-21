shader_type spatial;
render_mode unshaded, cull_disabled;

// Flat faces, one vertex-colour batch. Keep the glazed ceramic and warm timber
// readable even on the office's unlit side of the wall.
void fragment() {
	vec3 normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.)).xyz);
	vec3 color = pow(max(COLOR.rgb,vec3(.0001)),vec3(1./2.2));
	float light = dot(normal, normalize(vec3(.74,.89,.34)));
	float shade = .76 + .096*step(-.54,light) + .088*step(.045,light) + .094*step(.56,light);
	if (color.r > .99 && color.g > .94 && color.b < .81) shade = 1.04;
	if (color.b > color.r && color.g > .56 && color.b > .6) {
		color += .11 * smoothstep(.745,.91,abs(dot(NORMAL, normalize(vec3(.28,.56,.78)))));
	}
	color *= shade;
	ALBEDO = OUTPUT_IS_SRGB ? color : pow(color,vec3(2.2));
}
