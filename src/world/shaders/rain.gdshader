// Rain (WeatherLayer; docs/design/clouds.md, "Weather"): thin streaks in a
// box round the camera, falling and wrapped in world space so moving does
// not drag them along; a streak whose random number is over `intensity`, or
// that is under the ground (world map height), is not drawn. Each streak is
// one quad turned to the camera: VERTEX = its start in the box, UV.x = side,
// UV.y = top 0 / bottom 1, UV2.x = its random number.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

global uniform sampler2D world_map_ground : filter_linear, repeat_disable;
global uniform vec4 world_map_rect;

uniform float box = 50.0;
uniform float speed = 11.0;
uniform vec2 wind = vec2(0.0);
uniform float intensity = 1.0;
uniform float streak_length = 1.3;
uniform float streak_width = 0.022;
uniform vec4 rain_color : source_color = vec4(0.72, 0.76, 0.84, 0.3);

varying float v_alpha;

void vertex() {
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 fall = vec3(wind.x, -speed, wind.y);
	vec3 p = VERTEX + fall * TIME * (0.9 + UV2.y * 0.2);
	p = cam + mod(p - cam, vec3(box)) - vec3(box * 0.5);
	vec2 uv = (p.xz - world_map_rect.xy) * world_map_rect.z;
	float ground = textureLod(world_map_ground, uv, 0.0).a;
	bool hidden = UV2.x > intensity || p.y < max(ground, 0.0);
	vec3 dir = normalize(fall);
	vec3 to_cam = normalize(cam - p);
	vec3 side = normalize(cross(dir, to_cam)) * streak_width;
	vec3 v = p + dir * streak_length * UV.y + side * (UV.x - 0.5) * 2.0;
	VERTEX = hidden ? cam - vec3(0.0, 1000.0, 0.0) : v;
	float d = length(p - cam);
	v_alpha = (1.0 - smoothstep(box * 0.3, box * 0.5, d)) * smoothstep(0.5, 2.5, d);
}

void fragment() {
	ALBEDO = rain_color.rgb;
	ALPHA = rain_color.a * v_alpha;
}
