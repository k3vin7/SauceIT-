shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

// 0 = horizontal cross-section of the liner, 1 = falling sheet,
// 2 = broken edge and the upward splash thrown off the pool.
uniform int part = 1;
uniform float phase = 0.0;
uniform float waterline = 0.425;
uniform float level = 0.0;
uniform float tilt = 0.0;
varying vec3 local;
varying vec3 parcel;

float rand2(vec2 cell) {
	vec3 a = fract(cell.xyx * vec3(0.1031, 0.0973, 0.1030));
	a += dot(a, a.yzx + 31.32);
	return fract((a.x + a.y) * a.z);
}

float noise2(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	return mix(mix(rand2(cell), rand2(cell + vec2(1.0, 0.0)), t.x),
		mix(rand2(cell + vec2(0.0, 1.0)), rand2(cell + 1.0), t.x), t.y);
}

// Evaluate the *past* pose for each row of water. Old rows must not
// swing back up with the barrel. Matches BucketSpill.angle() until 2.2s.
float release_angle(float t) {
	return 0.19 * smoothstep(0.0, 0.61, t) + 1.76 * smoothstep(0.48, 1.67, t)
		- 0.10 * smoothstep(1.67, 1.93, t) - 1.94 * smoothstep(2.04, 3.34, t);
}

float discharge(float t) {
	return smoothstep(0.38, 1.06, t) * (1.0 - smoothstep(1.45, 2.20, t));
}

vec3 falling(float u, float t, float age) {
	float pitch = release_angle(t);
	float energy = discharge(t);
	float x = (1.405 * sqrt(energy) + 0.04) * u;
	// A deep surge crosses the mouth above the low point of the rim.
	// Only the final thin trickle hugs its edge.
	float crest = energy * (1.0 - u * u) * (0.82 + 0.073 * sin(13.0 * t + 8.0 * u));
	float z = sqrt(max(0.0, 1.558 * 1.558 - x * x)) - crest;
	float s = sin(pitch);
	float c = cos(pitch);
	vec3 lip = vec3(x, 5.17 + 1.195 * c - z * s, 1.195 * s + z * c);
	float outward = 0.57 + 2.28 * energy + 0.31 * sin(4.9 * t);
	vec3 v = vec3(u * (0.33 + 1.03 * energy), -0.38 - 1.19 * pitch, outward - 0.41 * u * u);
	vec3 pos = lip + age * (v - vec3(0.0, 4.9 * age, 0.0));
	// The ripples follow a parcel rather than sliding up a stationary mesh.
	float fold = sin(18.0 * u + 4.5 * t) * 0.48 + sin(41.0 * u - 7.5 * t) * 0.29;
	pos.z += fold * (0.032 + 0.23 * age);
	pos.x += 0.10 * age * sin(15.0 * t + u * 9.0);
	return pos;
}

void vertex() {
	parcel = vec3(0.0);
	if (part == 0) {
		// The fill surface stays horizontal. Fragment clipping follows
		// the sloping liner and the moving mouth of the bucket.
		VERTEX = vec3((UV.x - 0.5) * 4.0, 5.17 + level, (UV.y - 0.5) * 4.0);
	} else if (part == 1) {
		float u = UV.x * 2.0 - 1.0;
		float t = mix(min(phase, 2.20), max(0.38, phase - 1.21), UV.y);
		float age = max(0.0, phase - t);
		VERTEX = falling(u, t, age);
		parcel = vec3(u, t, age);
	} else {
		float id = float(INSTANCE_ID);
		float a = rand2(vec2(id, 21.0));
		float b = rand2(vec2(id, 3.0));
		float k = rand2(vec2(id, 13.0));
		float t = 0.54 + 1.57 * a;
		float age = phase - t;
		float energy = discharge(t);
		float u = (b < 0.5 ? -1.0 : 1.0) * (0.87 + 0.22 * k);
		vec3 point;
		float size = 0.021 + 0.045 * b;
		if (mod(id, 3.0) < 1.0) {
			point = falling(u, t, age);
			point.xz += vec2(u * k, b - 0.25) * age;
			point.y -= age * k;
			size *= smoothstep(0.03, 0.2, age);
		} else {
			// Solve for the pool intersection of this parcel before
			// emitting spray. The splash outlives the main pour.
			u = 2.0 * b - 1.0;
			float height = falling(u, t, 0.0).y - waterline;
			float down = 0.38 + 1.19 * release_angle(t);
			float flight = (sqrt(down * down + 19.6 * height) - down) / 9.8;
			age -= flight;
			point = falling(u, t, flight);
			float az = k * TAU;
			float speed = 1.22 + 3.1 * energy;
			point += age * vec3(cos(az) * speed, (1.7 + 3.2 * k) * energy - 4.9 * age, sin(az) * speed);
			size *= smoothstep(0.0, 0.04, age) * (1.0 - smoothstep(0.4, 0.94, age));
		}
		parcel.x = k;
		VERTEX = point + VERTEX * vec3(1.0, 1.55, 1.0) * size * step(0.0, age);
	}
	local = VERTEX;
}

void fragment() {
	vec3 foam = vec3(0.95, 0.998, 1.0);
	if (part == 0) {
		float h = cos(tilt) * level + sin(tilt) * local.z;
		float z = -sin(tilt) * level + cos(tilt) * local.z;
		float edge = (1.207 + 0.226 * h) - length(vec2(local.x, z));
		if (edge < 0.0 || h > 1.175 || h < -1.02) { discard; }
		float bubbles = noise2(local.xz * 5.9 + vec2(phase * 0.77, phase));
		float white = max(1.0 - smoothstep(0.015, 0.09, edge), smoothstep(0.70, 0.89, bubbles));
		ALBEDO = mix(vec3(0.19, 0.74, 0.81), foam, white);
		ALPHA = 0.94;
	} else if (part == 1) {
		if (local.y < waterline) { discard; }
		float u = parcel.x;
		float t = parcel.y;
		float age = parcel.z;
		float energy = discharge(t);
		float ripple = noise2(vec2(u * 12.7, t * 9.2 + u * u));
		float speck = noise2(vec2(u * 41.0, t * 31.0));
		float rim = abs(u) + (ripple - 0.55) * (0.09 + age * 0.22);
		float holes = max(0.0, 0.56 - energy) * 0.91 + age * 0.22 + smoothstep(0.75, 1.0, rim) * 0.32;
		if (rim > 1.0 || ripple * 0.62 + speck * 0.38 < holes) { discard; }
		float bubbles = smoothstep(0.36, 0.81, ripple * 0.61 + speck * 0.28 + age * 0.28);
		float edge = max(smoothstep(0.79, 1.0, rim), 1.0 - smoothstep(0.0, 0.065, age));
		float white = max(edge, bubbles);
		ALBEDO = mix(mix(vec3(0.24, 0.74, 0.82), vec3(0.70, 0.93, 0.98), ripple), foam, white);
		ALPHA = (0.57 + 0.32 * white + 0.08 * energy) * smoothstep(0.0, 0.055, energy);
	} else {
		if (local.y < waterline) { discard; }
		ALBEDO = mix(vec3(0.60, 0.91, 0.96), foam, parcel.x);
		ALPHA = 0.87;
	}
}
