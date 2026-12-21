shader_type spatial;
render_mode unshaded;

// Folds and stitched hems move with the existing sliding curtain.
varying vec2 cloth;
void vertex() {
	// The box has a corner at either end of each axis. Its side UVs rotate.
	cloth = vec2(step(0., VERTEX.z), 2. * step(0., VERTEX.y));
}
void fragment() {
	float pleat = cos((cloth.x * 5. - .5) * 6.283185);
	float hem = abs(cloth.y - .188);
	vec3 color = vec3(.068,.448,.424);
	if (hem < .054 || abs(hem - .094) < .012 || abs(cloth.y - 1.85) < .014) {
		color = vec3(.955,.864,.635);
	}
	color *= .87 + .133 * smoothstep(-.85,.3,pleat) + .061 * step(.77,pleat);
	color *= .84 + .16 * smoothstep(.0,.11,min(cloth.y,2.-cloth.y));
	ALBEDO = OUTPUT_IS_SRGB ? color : pow(color,vec3(2.2));
}
