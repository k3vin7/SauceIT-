shader_type spatial;
render_mode unshaded;

// Glazed wall, wet floor, celadon pool, cobalt pool, stone coping, mural.
// World space keeps the mortar continuous across the separately baked walls.
uniform int finish : hint_enum("Wall", "Floor", "Jade", "Cobalt", "Stone", "Mural") = 0;
uniform sampler2D panorama : source_color, filter_linear_mipmap, repeat_disable;
varying vec3 world;
varying vec3 n;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	n = MODEL_NORMAL_MATRIX * NORMAL;
}

float random_tile(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031, .1030, .0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float seam(vec2 p, float w) {
	vec2 d = .5 - abs(fract(p) - .5);
	vec2 aa = max(fwidth(p) * .7, vec2(.0001));
	vec2 line = 1.0 - smoothstep(vec2(w) - aa, vec2(w) + aa, d);
	return max(line.x, line.y) * (1.0-smoothstep(.29,.82,max(aa.x,aa.y)));
}

float contact(vec2 p, vec2 size) {
	return 1.0 - smoothstep(-.02, .36, length(max(abs(p)-size,vec2(0.0))));
}

void fragment() {
	vec2 room = vec2(15.0 - world.z, -9.0 - world.x);
	float height = world.y;
	bool horizontal = abs(n.y) > .65;
	float along = abs(n.x) > .65 ? world.z : world.x;
	vec2 p = horizontal ? world.xz : vec2(along, height);
	vec2 grid = p / .24;
	vec3 ivory = vec3(.989,.913,.758);
	vec3 jade = vec3(.108,.412,.392);
	vec3 dark = vec3(.067,.276,.281);
	vec3 honey = vec3(.942,.647,.267);
	vec3 color = ivory;
	float shade = .926 + .069*n.y + .039*n.x - .013*n.z;
	float width = .013;
	if (finish == 0) {
		// Horizontal border of amber lozenges between two bands of bottle green.
		if (height < 1.26) {
			color = height < .146 ? dark : vec3(.24,.606,.545);
			grid = p / .21;
		} else if (height < 1.55) {
			float h = abs(height - 1.405);
			float x = abs(fract(along/.346) - .5) * .346;
			color = h > .116 ? dark : (h > .085 ? honey : jade);
			if ((x + h) < .082) color = (x+h) < .037 ? honey : ivory;
			grid = p / .173;
		} else {
			grid = (p-vec2(0.,1.55))/vec2(.37,.245);
			grid.x += .5*mod(floor(grid.y),2.);
			color = mix(ivory,vec3(1.,.973,.857),smoothstep(1.57,3.3,height));
		}
		shade *= .8+.2*smoothstep(0.,.42,height);
		shade *= 1.-.13*smoothstep(4.05,4.78,height);
	} else if (finish == 1) {
		grid = room/.38;
		vec2 offset = abs(fract(grid*.5+.5)-.5)*2.;
		float cutter = offset.x+offset.y;
		color = vec3(.957,.898,.75);
		if (cutter < .249) color = cutter < .073 ? honey : jade;
		float edge = min(4.78-abs(room.x),3.78-abs(room.y));
		if (room.x > -1.70 && room.y > 0.) {
			edge = min(min(4.78-room.x,room.x+1.70),7.38-room.y);
		}
		if (edge < .205 || abs(edge-.289) < .015) color = jade;
		if (room.y < -3.34 && abs(room.x)<1.5) color = vec3(.957,.898,.75);
		float shadow = contact(room-vec2(1.54,3.922),vec2(3.22,3.44));
		shadow = max(shadow,contact(room-vec2(.15,-.05),vec2(.91,.584)));
		shadow = max(shadow,contact(room-vec2(3.31,-.05),vec2(.852,.584)));
		shadow = max(shadow,contact(room-vec2(-3.4,2.3),vec2(1.475,1.58)));
		shadow = max(shadow,contact(room-vec2(-4.475,-2.4),vec2(.35,1.12)));
		shadow = max(shadow,contact(room-vec2(-2.66,-3.47),vec2(1.,.34)));
		shadow = max(shadow,contact(room-vec2(4.397,-2.391),vec2(.375,1.38)));
		shadow = max(shadow,contact(room-vec2(3.55,-2.16),vec2(.186)));
		shadow = max(shadow,contact(room-vec2(3.41,-3.196),vec2(.186)));
		shade *= 1.-.26*shadow;
		shade *= .87+.13*smoothstep(.0,.67,edge);
	} else if (finish == 2 || finish == 3) {
		grid = p/vec2(.185,.1575);
		color = finish == 2 ? vec3(.09,.485,.438) : vec3(.145,.399,.566);
		if (!horizontal && height < .085) color *= .64;
		width = .022;
	} else if (finish == 4) {
		grid = (p+vec2(.023,.002))/vec2(.534,.42);
		color = horizontal ? vec3(1.,.933,.797) : vec3(.854,.737,.567);
		if (!horizontal && height < .713) color = dark;
	} else {
		grid = UV * vec2(99.,36.);
		color = texture(panorama,UV).rgb;
		color *= .965+.07*random_tile(floor(grid));
		color = mix(color,vec3(.441,.522,.471),.44*seam(grid,.036));
	}
	if (finish != 5) {
		float pick = random_tile(floor(grid));
		color *= shade * mix(.947,1.04,pick);
		color += .047 * (1.-smoothstep(.01,.085,fract(grid.y))) * step(.5,fract(-grid.y));
		color = mix(color, vec3(.434,.462,.396), .61 * seam(grid,width));
	}
	ALBEDO = OUTPUT_IS_SRGB ? color : pow(max(color,vec3(0.)),vec3(2.2));
}
