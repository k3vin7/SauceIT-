shader_type spatial;
render_mode specular_disabled;

#include "res://assets/cartoon/prop_metal.gdshaderinc"

uniform vec4 pigment : source_color;
uniform float finish;
uniform bool fabric;
uniform bool skin;
uniform bool metal;
varying vec3 local_pos;
void vertex() { local_pos = VERTEX; }
void fragment() {
	vec3 n = normalize(NORMAL);
	float edge = pow(1.0 - max(dot(n,VIEW),0.0),3.0);
	float weave = 1.0;
	if (fabric) {
		float lod = 1.0-smoothstep(.002,.014,length(fwidth(local_pos)));
		weave += .063 * lod * sin(490.0*local_pos.y)*cos(410.0*(local_pos.x+local_pos.z));
	}
	float contact = pow(max(.08,COLOR.r),.72);
	vec3 dye = pigment.rgb * weave;
	if (skin) {
		dye *= vec3(1.0,COLOR.g,pow(COLOR.g,1.25));
	}
	float key=clamp(.48+.52*dot(n,normalize(vec3(-.42,.78,.48))),0.,1.);
	float rim=smoothstep(.38,1.,dot(n,normalize(vec3(.72,.62,-.34))));
	vec3 shade=mix(vec3(.38,.30,.27),vec3(1.025,1.0,.96),key*sqrt(key));
	vec3 half_dir=normalize(VIEW+vec3(-.4,.68,.63));
	float highlight=pow(max(0.,dot(n,half_dir)),mix(130.,18.,finish));
	float gloss=fabric ? .014 : mix(.53,.047,finish);
	vec3 spark=vec3(1.,.89,.75)*(highlight*gloss+rim*.34+edge*.084);
	if (metal) {
		// Only explicitly metallic accessories. Keep the rig's contact
		// shading, without its animated sparkle or camera-space stripes.
		dye = prop_metal(dye, normalize(mat3(INV_VIEW_MATRIX) * n), dot(n, VIEW));
		spark = vec3(0.0);
	}
	// Keep a readable warm fill in unlit preview worlds. Direct light, shadows
	// and the environment still affect the surface in each stage.
	if(skin) { spark += vec3(.071,.044,.035)*pow(key,4.); }
	ALBEDO = dye * contact * .25;
	EMISSION = (dye*shade*.934 + spark)*contact;
	ROUGHNESS = metal ? PROP_METAL_ROUGHNESS : (fabric ? .87 : finish);
}
