// Grass blades (GrassLayer). One triangle a blade, turned to the camera,
// placed on the ground from the GrassMap textures, thinned and widened with
// distance (GrassRules.keep / widen), swayed by the wind (WindField.gust)
// and bent away from dragons (GrassRules.bend). Change those together with
// this file. See docs/design/grass.md.
shader_type spatial;
render_mode cull_disabled, world_vertex_coords, specular_disabled;

#include "res://src/world/shaders/cloud_shadow.gdshaderinc"

const int MAX_PUSHERS = 16;
const float TAU_F = 6.28318530718;

#include "res://src/world/shaders/scorch.gdshaderinc"
uniform sampler2D grass_data : filter_linear, repeat_enable;
uniform sampler2D grass_root : source_color, filter_linear, repeat_enable;
uniform sampler2D grass_tip : source_color, filter_linear, repeat_enable;
uniform float map_extent = 1024.0;
uniform float near = 20.0;
uniform float max_widen = 6.0;
uniform float draw_range = 300.0;
uniform float far_fade = 0.15;
uniform float max_bend = 1.3;
uniform float blade_width = 0.1;
uniform vec2 wind = vec2(0.3, 0.0);
uniform float wind_time = 0.0;
uniform int push_count = 0;
uniform vec4 push_a[MAX_PUSHERS]; // ground x, y, z, radius
uniform vec4 push_b[MAX_PUSHERS]; // path dir x, z, strength, downdraft
uniform vec4 push_c[MAX_PUSHERS]; // downdraft radius, beat phase

varying float v_t;
varying vec3 v_root_col;
varying vec3 v_tip_col;
varying vec3 v_world;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// WindField.gust
float gust(vec2 w, vec2 p, float t) {
	vec2 dir = length(w) > 0.0001 ? normalize(w) : vec2(1.0, 0.0);
	float along = dot(p, dir);
	float a = sin(TAU_F * (along - t * 6.0) / 40.0) * 0.5 + 0.5;
	float b = sin(TAU_F * (along - t * 7.8) / 17.0 + 1.7) * 0.5 + 0.5;
	return 0.35 + a * 0.8 + b * 0.35;
}

// GrassRules.bend
vec2 push_bend(int i, vec2 root) {
	vec4 a = push_a[i];
	vec4 b = push_b[i];
	vec4 c = push_c[i];
	vec2 off = root - a.xz;
	float dist = length(off);
	vec2 out_dir = dist > 0.001 ? off / dist : b.xy;
	vec2 bend = vec2(0.0);
	if (a.w > 0.0) {
		float f = clamp(1.0 - dist / a.w, 0.0, 1.0);
		vec2 pd = out_dir + b.xy * 0.6;
		if (length(pd) > 0.001) {
			bend += normalize(pd) * b.z * f * f;
		}
	}
	if (c.x > 0.0) {
		float f2 = clamp(1.0 - dist / c.x, 0.0, 1.0);
		float pulse = 0.65 + 0.35 * sin(c.y - dist * 0.9);
		bend += out_dir * b.w * f2 * f2 * pulse;
	}
	return bend;
}

void vertex() {
	vec3 root = VERTEX;
	vec2 uv = root.xz / map_extent;
	vec4 d = textureLod(grass_data, uv, 0.0);
	float rank = UV2.x;
	float rnd = UV2.y;
	// Varies per place, so the 16 m tiles do not repeat.
	float here = hash12(floor(root.xz * 8.0) + 0.5);
	root.y = d.x - 0.1;
	vec3 to_cam = CAMERA_POSITION_WORLD - root;
	float dist = length(to_cam);
	float k = dist <= near ? 1.0 : (near / dist) * (near / dist);
	float kept = clamp((k - rank) / max(k * 0.25, 0.00001), 0.0, 1.0);
	float dense = clamp((d.y * 1.15 - here) / 0.15, 0.0, 1.0);
	float fade = clamp((draw_range - dist) / (draw_range * far_fade), 0.0, 1.0);
	vec2 scorch = scorch_at(root.xz);
	float grow = kept * dense * fade * (1.0 - scorch.y);
	float height = d.z * (0.6 + 0.8 * fract(rnd + here)) * grow;
	float width = blade_width * min(1.0 / sqrt(k), max_widen) * (0.7 + 0.6 * rnd) * grow;

	vec2 view_h = to_cam.xz;
	view_h = length(view_h) > 0.001 ? normalize(view_h) : vec2(0.0, 1.0);
	vec2 side = vec2(-view_h.y, view_h.x);

	vec2 bend = vec2(0.0);
	if (UV.y > 0.5 && height > 0.001) {
		float wl = length(wind);
		bend = wind * gust(wind, root.xz, wind_time) * 0.6;
		bend += side * sin(wind_time * (3.0 + 2.0 * rnd) + rnd * TAU_F) * 0.08 * (0.3 + wl);
		bend += vec2(rnd - 0.5, here - 0.5) * 0.25;  // each blade leans its own way
		for (int i = 0; i < push_count; i++) {
			bend += push_bend(i, root.xz);
		}
		float bl = length(bend);
		if (bl > max_bend) {
			bend *= max_bend / bl;
		}
	}
	vec3 p = root;
	if (UV.y > 0.5) {
		float up = sqrt(max(1.0 - 0.55 * dot(bend, bend), 0.12));
		p += vec3(bend.x * height, height * up, bend.y * height);
	} else {
		p.xz += side * UV.x * width * 0.5;
	}
	VERTEX = p;
	NORMAL = vec3(0.0, 1.0, 0.0);
	v_t = UV.y;
	v_root_col = textureLod(grass_root, uv, 0.0).rgb * (0.85 + 0.3 * rnd);
	v_tip_col = textureLod(grass_tip, uv, 0.0).rgb * (0.85 + 0.3 * fract(rnd * 7.13));
	// Blades growing back on charred ground start out sooty.
	v_root_col *= 1.0 - 0.85 * scorch.x;
	v_tip_col *= 1.0 - 0.6 * scorch.x;
	v_world = p;
}

void fragment() {
	// Three hard bands root to tip and a chunky world-space pixel tint:
	// the low-res look.
	float band = min(floor(v_t * 3.0), 2.0) * 0.5;
	vec3 col = mix(v_root_col * 0.8, v_tip_col, band);
	float px = hash12(floor(v_world.xz * 6.0) + floor(v_world.y * 6.0) * 7.31);
	col *= 0.9 + 0.2 * px;
	ALBEDO = col * cloud_shadow_factor(v_world, vec3(0.0, 1.0, 0.0));
	ROUGHNESS = 1.0;
	// Lit like the ground it stands on, whichever side is seen.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
