// Shared body of flora_one_sided / flora_two_sided.gdshader.
#include "res://src/world/shaders/cloud_shadow.gdshaderinc"

varying vec3 v_color;

void vertex() {
	vec3 c = COLOR.rgb;
	// sRGB to linear, as StandardMaterial3D's vertex_color_is_srgb does.
	v_color = mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}

void fragment() {
	// From the view-space position: a MultiMesh's instance transform is
	// not in MODEL_MATRIX.
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	ALBEDO = v_color * cloud_shadow_factor(world_pos, world_n);
	ROUGHNESS = 1.0;
}
