shader_type spatial;
render_mode unshaded, cull_disabled;

uniform bool bubble = false;
uniform sampler2D texas_red : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float seconds = 0.0;
uniform float heat : hint_range(0.0, 1.0) = 0.0;
varying vec2 pool;
varying float sauce;
varying float meat;

void vertex() {
	// The three red pigments in the original mesh are the liquid. Keep the
	// browned faces of the meat and the small diced toppings distinct.
	pool = VERTEX.xz;
	sauce = step(0.40, COLOR.r) * (1.0 - step(0.18, COLOR.g));
	meat = 1.0 - step(0.40, COLOR.r);
	if (!bubble) {
		float swell = sin(pool.x * 18.0 + seconds * 7.0) * sin(pool.y * 21.0 - seconds * 5.0);
		VERTEX.y += heat * 0.058 * swell * smoothstep(-0.25, 0.2, VERTEX.y);
		// The sauce spreads to 17% of its height. Preserve the raised meat.
		VERTEX.y += UV.x * heat * mix(1.9, 5.6, meat);
		if (OUTPUT_IS_SRGB) {
			COLOR.rgb = mix(COLOR.rgb * 12.92, 1.055 * pow(COLOR.rgb, vec3(1.0 / 2.4)) - 0.055,
				step(vec3(0.0031308), COLOR.rgb));
		}
	}
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float gloss = dot(n, normalize(vec3(-0.38, 0.55, 0.75)));
	if (bubble) {
		// Thin film of red oil over the rising steam.
		float fresnel = 1.0 - abs(dot(n, VIEW));
		vec3 cap = mix(vec3(0.59, 0.055, 0.005), vec3(1.0, 0.36, 0.025), smoothstep(0.15, 0.83, fresnel));
		cap += vec3(0.29, 0.15, 0.035) * smoothstep(0.28, 0.92, gloss);
		ALBEDO = mix(cap, vec3(1.0, 0.88, 0.55), smoothstep(0.94, 0.97, gloss));
	} else {
		// Keep the stew attached to the spreading mesh. Small changes in
		// relief catch light along the beef and pools of hot chili oil.
		vec2 roll = sin(pool.yx * 24.0 + seconds * vec2(3.4, -2.7));
		vec2 uv = vec2(0.5) + pool * 1.05 + 0.004 * heat * roll;
		vec4 stew = texture(texas_red, uv);
		vec2 texel = vec2(1.6 / 512.0, 0.0);
		vec2 slope = vec2(texture(texas_red, uv + texel).a, texture(texas_red, uv + texel.yx).a) - stew.a;
		float oil = (1.0 - smoothstep(0.42, 0.61, stew.a)) * smoothstep(0.48, 0.91, stew.r);
		float shine = dot(slope, vec2(0.57, 0.82)) + 0.024 * heat * (roll.x + roll.y);
		float flash = smoothstep(0.041, 0.095, shine) * oil;
		float facing = clamp(0.72 + n.y * 0.30 - 0.065 * n.x, 0.52, 1.0);
		vec3 gravy = stew.rgb * facing * vec3(0.98, 0.82, 0.75) * (0.83 + 0.17 * heat);
		gravy += vec3(0.095, 0.037, 0.01) * oil * heat;
		vec3 beef = COLOR.rgb * (0.29 + 0.83 * facing) * (0.62 + 0.57 * stew.r);
		beef *= mix(vec3(1.0), vec3(0.92, 0.79, 0.71), meat);
		vec3 color = mix(beef, gravy, sauce);
		color += vec3(0.53, 0.36, 0.17) * (flash + oil * 0.21 * smoothstep(0.95, 0.99, gloss));
		ALBEDO = color;
	}
}
