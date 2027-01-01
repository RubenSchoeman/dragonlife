// Shared body of flora_tree / flora_leaves.gdshader: trees with FloraLeaves'
// meshes. UV.x = 1 on leaves, UV.y = 1 at a leaf's tip.
#include "res://src/world/shaders/cloud_shadow.gdshaderinc"

// WindField, fed by FloraLayer (the same wind as the grass).
uniform vec2 wind = vec2(0.3, 0.0);
uniform float wind_time = 0.0;
// How far (model metres) a strong wind leans the top of a crown.
const float SWAY = 0.12;

varying vec3 v_color;
varying vec3 v_local;
varying float v_leaf;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	vec3 c = COLOR.rgb;
	// sRGB to linear, as StandardMaterial3D's vertex_color_is_srgb does.
	c = mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
	vec3 foot = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[1].xyz);
	// Every tree its own shade: lighter or darker, yellower or bluer.
	float r1 = hash13(floor(foot * 3.0));
	float r2 = hash13(floor(foot * 3.0) + 17.0);
	v_color = mix(c, c * vec3(0.86 + 0.34 * r1, 0.88 + 0.26 * r1, 0.8 + 0.35 * r2), UV.x);
	v_leaf = UV.x;
	v_local = VERTEX * size;
	// Lean with the wind, more higher up; the leaf tips flutter.
	float h = max(VERTEX.y, 0.0) / 8.0;
	float gust = 0.6 + 0.4 * sin(wind_time * 0.9 + foot.x * 0.05 + foot.z * 0.03);
	vec3 lean = transpose(mat3(MODEL_MATRIX)) * vec3(wind.x, 0.0, wind.y) / size;
	VERTEX += lean * (h * h * gust * SWAY)
			+ NORMAL * (UV.y * 0.05 * sin(wind_time * 2.6 + foot.x + VERTEX.x * 3.0 + VERTEX.y * 2.0));
}

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	// Chunky tint as on the grass; gone far off, where it would shimmer.
	float px = mix(0.88 + 0.24 * hash13(floor(v_local * 3.0) + 0.5), 1.0, smoothstep(150.0, 350.0, -VERTEX.z));
	// A leaf smaller than a pixel is shaded beside itself, where its colours
	// run on past their ends (even below black): kept in range.
	vec3 color = clamp(v_color, vec3(0.0), vec3(1.0));
	ALBEDO = color * px * cloud_shadow_factor(world_pos, world_n);
	ROUGHNESS = 1.0;
	BACKLIGHT = color * 0.25 * clamp(v_leaf, 0.0, 1.0);
}
