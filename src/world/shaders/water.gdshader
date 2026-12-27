shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Sea and lake surface: one flat plane at sea level that follows the camera.

global uniform sampler2D world_map_ground : filter_linear, repeat_disable;
global uniform vec4 world_map_rect;

uniform vec3 u_shallow_color : source_color = vec3(0.16, 0.50, 0.55);
uniform vec3 u_deep_color : source_color = vec3(0.05, 0.20, 0.38);
// Land this far above sea level hides the plane (it would show inside caves).
uniform float u_hide_above = 8.0;

#include "res://src/world/shaders/cloud_shadow.gdshaderinc"

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = (v_world_pos.xz - world_map_rect.xy) * world_map_rect.z;
	float ground = texture(world_map_ground, uv).a;
	if (ground > u_hide_above) {
		discard;
	}
	float depth = clamp(-ground / 14.0, 0.0, 1.0);
	// Small moving ripples in the normal only; the surface itself stays flat.
	vec2 p = v_world_pos.xz * 0.35;
	vec3 ripple = vec3(sin(p.x + TIME * 1.3) + sin(p.y * 1.7 - TIME), 0.0, cos(p.y + TIME * 1.1) + cos(p.x * 1.3 + TIME * 0.7)) * 0.02;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(0.0, 1.0, 0.0) + ripple), 0.0)).xyz);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = mix(u_shallow_color, u_deep_color, depth) * cloud_shadow_factor(v_world_pos, vec3(0.0, 1.0, 0.0));
	ALPHA = mix(0.55, 0.93, depth);
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
}
