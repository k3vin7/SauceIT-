shader_type spatial;
render_mode specular_disabled;

uniform bool vertex_pigment = true;
uniform float heat : hint_range(0,1) = 0.0;
uniform float pressure : hint_range(0,1) = 0.0;
uniform float bite : hint_range(0,1) = 0.0;
uniform float split = 1.0;
uniform vec3 blisters = vec3(0.0);

void vertex() {
	// Only blister vertices carry an offset. Keep the dough and axle fixed.
	float stage = CUSTOM0.w;
	float t = clamp((pressure - .09 * stage) / (.68 + .07 * stage), 0., 1.);
	float swell = max(t * (2. - t), blisters[clamp(int(stage), 0, 2)]);
	NORMAL = normalize(mix(NORMAL, CUSTOM1.xyz, swell));
	VERTEX += CUSTOM0.xyz * swell;
	// Match the two radial weight bands in the Blender rig.
	vec2 axle = VERTEX.yz - vec2(.59554, .014448);
	// Each blister follows its root, even when the cap extends over the jaw.
	float r = CUSTOM1.w > 0.0 ? CUSTOM1.w : length(axle);
	float jaw = 1.0 - .53 * bite * (1.0 - smoothstep(.252, .432, r));
	float width = mix(1.0, split, smoothstep(.446, .551, r));
	VERTEX.y = .59554 + axle.x * jaw;
	VERTEX.x *= width;
	NORMAL = normalize(NORMAL / vec3(width, jaw, 1.0));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float contact = pow(max(.08, UV.x), .72);
	float key = clamp(.48 + .52*dot(n, normalize(vec3(-.42,.78,.48))), 0., 1.);
	vec3 fill = mix(vec3(.38,.30,.27),vec3(1.025,1.,.96),key*sqrt(key));
	float rim = smoothstep(.38,1.,dot(n,normalize(vec3(.72,.62,-.34))));
	float glint = pow(max(0.,dot(n,normalize(VIEW+vec3(-.4,.68,.63)))),mix(130.,18.,UV.y));
	vec3 icing = vertex_pigment ? COLOR.rgb : vec3(1.);
	ALBEDO = icing * contact * .25;
	EMISSION = (icing * fill * .934 + vec3(1.,.89,.75) * (glint * .35 + rim * .34)) * contact
		+ heat * vec3(.55,.095,.02);
	ROUGHNESS = UV.y;
}
