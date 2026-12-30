// Fog in the woods on nights after rain (ForestFog; docs/design/forest_fog.md).
// One quad over the whole screen: for each pixel it walks from the camera to
// what the depth buffer holds there and adds up the fog on the way. The fog
// lies on the ground where the world map says there are woods; its top is a
// slow drifting low-poly surface, each facet its own shade, like the clouds.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

global uniform sampler2D world_map_ground : filter_linear, repeat_disable;
// r = how wooded the land is for fog (WorldMap, FogRules.woods).
global uniform sampler2D world_map_tree_info : filter_linear, repeat_disable, hint_default_black;
global uniform vec4 world_map_rect;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

const int STEPS = 40; // most rays need far fewer
const int MAX_GUSTS = 8;

uniform float amount = 1.0;
uniform float woods_min = 0.0;
uniform vec2 drift = vec2(0.0);
uniform vec3 low_color : source_color = vec3(0.13, 0.16, 0.21);
uniform vec3 top_color : source_color = vec3(0.24, 0.29, 0.36);
// Fog per metre where it is thickest (3 / this = how far one sees, m).
uniform float thickness = 0.048;
// The first step in the fog (m), how much longer each is after it, and how
// far it looks.
uniform float first_step = 1.6;
uniform float step_growth = 0.1;
uniform float max_range = 1800.0;
// Height (m) of the fog's top over the ground, and its lumps on top of that.
uniform float height = 7.0;
uniform float lump = 9.0;

uniform int gust_count = 0;
uniform vec4 gust_from[MAX_GUSTS]; // where it starts, radius at its far end
uniform vec4 gust_to[MAX_GUSTS]; // where it has got to, how clear it is

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Noise made of flat triangles: xy = its slope (one value per facet), z = its height.
vec3 facets(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	if (f.x + f.y < 1.0) {
		float a = hash12(i);
		vec2 g = vec2(b - a, c - a);
		return vec3(g, a + dot(g, f));
	}
	float d = hash12(i + vec2(1.0, 1.0));
	vec2 g = vec2(d - c, d - b);
	return vec3(g, d - dot(g, 1.0 - f));
}

float bayer4(vec2 p) {
	ivec2 i = ivec2(p) % 4;
	int idx = i.x + i.y * 4;
	const float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[idx] + 0.5) / 16.0;
}

// The gusts at `p`: how much of the fog is left, and more of it piled up
// round the gap's far side.
float gusts(vec3 p) {
	float k = 1.0;
	for (int i = 0; i < gust_count; i++) {
		vec3 a = gust_from[i].xyz;
		vec3 ab = gust_to[i].xyz - a;
		float s = clamp(dot(p - a, ab) / max(dot(ab, ab), 0.01), 0.0, 1.0);
		float r = gust_from[i].w * mix(0.55, 1.0, s);
		float d = length(p - a - ab * s) / r;
		float clear = gust_to[i].w;
		k *= 1.0 - clear * (1.0 - smoothstep(0.65, 1.0, d));
		k += clear * s * 0.8 * smoothstep(0.9, 1.15, d) * (1.0 - smoothstep(1.15, 1.6, d));
	}
	return k;
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, max(depth, 0.0000001), 1.0);
	vec3 view_pos = v.xyz / v.w;
	float reach = min(length(view_pos), max_range);
	vec3 dir = normalize((INV_VIEW_MATRIX * vec4(view_pos, 0.0)).xyz);
	vec3 from = CAMERA_POSITION_WORLD;
	float jitter = bayer4(FRAGCOORD.xy);

	float left = 1.0; // light that still gets through
	vec3 seen = vec3(0.0);
	float t = 0.0;
	float inside = 0.0; // how far (m) it has come since it got to the fog
	for (int i = 0; i < STEPS; i++) {
		float len = first_step + inside * step_growth + t * 0.006;
		vec3 p = from + dir * (t + len * jitter);
		vec2 uv = (p.xz - world_map_rect.xy) * world_map_rect.z;
		float ground = max(textureLod(world_map_ground, uv, 0.0).a, 0.0);
		float over = p.y - ground;
		float roof = height + lump;
		if (over > roof) {
			// Over the fog: on to where it could begin.
			if (dir.y > 0.05) {
				break;
			}
			// (the ground may rise toward the ray, seldom steeper than this).
			t += max(len + t * 0.015, (over - roof) / (max(-dir.y, 0.0) + 0.35));
			if (t >= reach) {
				break;
			}
			continue;
		}
		len = min(len, reach - t);
		float woods = max(textureLod(world_map_tree_info, uv, 0.0).r, woods_min);
		if (woods > 0.01 && over > -14.0) {
			vec3 big = facets((p.xz - drift) / 34.0);
			vec3 small = facets((p.xz - drift * 1.6) / 13.0 + 7.3);
			float top = (height + lump * (big.z * 0.75 + small.z * 0.25)) * mix(0.4, 1.0, woods);
			float d = 1.0 - smoothstep(top * 0.7, top, over);
			d *= (0.55 + 0.75 * big.z) * smoothstep(0.0, 0.7, woods);
			d *= smoothstep(-14.0, -8.0, over);
			if (gust_count > 0) {
				d *= gusts(p);
			}
			float through = exp(-d * thickness * amount * len);
			vec2 slope = big.xy + small.xy * 0.4;
			// Facets show on the top only: inside, their edges would stand as walls.
			float lean = 1.0 + 0.6 * clamp(dot(slope, vec2(0.6, 0.8)), -1.0, 1.0) * smoothstep(0.55, 0.9, over / top);
			vec3 col = mix(low_color, top_color, clamp(over / top, 0.0, 1.0)) * lean;
			seen += left * (1.0 - through) * col;
			left *= through;
		}
		t += len;
		inside += len;
		if (left < 0.02 || t >= reach) {
			break;
		}
	}
	float a = 1.0 - left;
	if (a < 0.004) {
		discard;
	}
	ALBEDO = seen / a;
	ALPHA = a;
}
