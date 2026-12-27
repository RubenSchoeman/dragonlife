// Charred ground left by wildfire (ScorchMap; docs/design/abilities.md,
// "Charred ground"). texel: r = cover, g = cover x game seconds it burnt.
global uniform sampler2D scorch_map : filter_linear, repeat_disable, hint_default_black;
// xy = world x,z of the map corner, z = 1 / map size in metres.
global uniform vec4 scorch_rect;
// x = game seconds now, y = game seconds a scar lasts.
global uniform vec4 scorch_time;

// (black, bare) at world x,z: how black the ground is and how much of its
// grass is burnt away, 0..1. Same curves as FireRules.scar_char/scar_bare.
vec2 scorch_at(vec2 xz) {
	vec2 uv = (xz - scorch_rect.xy) * scorch_rect.z;
	if (uv.x <= 0.0 || uv.y <= 0.0 || uv.x >= 1.0 || uv.y >= 1.0) {
		return vec2(0.0);
	}
	vec2 s = textureLod(scorch_map, uv, 0.0).rg;
	if (s.x < 0.01) {
		return vec2(0.0);
	}
	float age = (scorch_time.x - s.y / s.x) / max(scorch_time.y, 0.001);
	float cover = smoothstep(0.15, 0.6, s.x);
	return vec2(1.0 - smoothstep(0.5, 1.0, age), 1.0 - smoothstep(0.25, 0.95, age)) * cover;
}
