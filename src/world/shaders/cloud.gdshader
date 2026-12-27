// Clouds (CloudLayer, CloudMeshes; docs/design/clouds.md). Opaque,
// flat-shaded, coloured per face. Lit with a soft wrap so the shaded side
// stays a light grey. Near the camera they dither away (a dragon can fly into
// one). Their own, thinner fog: the world's fog would wash out high clouds.
shader_type spatial;
render_mode cull_back, shadows_disabled, specular_disabled;

uniform vec3 fog_color : source_color = vec3(0.62, 0.77, 0.93);
uniform float fog_density = 0.00018;
// Fully gone nearer than x, fully drawn from y (m from the camera).
uniform vec2 near_fade = vec2(35.0, 160.0);
uniform float wrap = 0.6;

float bayer4(vec2 p) {
	ivec2 i = ivec2(p) % 4;
	int idx = i.x + i.y * 4;
	const float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[idx] + 0.5) / 16.0;
}

void fragment() {
	float dist = length(VERTEX);
	float fade = smoothstep(near_fade.x, near_fade.y, dist);
	if (fade < 1.0 && fade <= bayer4(FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	FOG = vec4(fog_color, 1.0 - exp(-dist * fog_density));
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * lit / PI;
}
