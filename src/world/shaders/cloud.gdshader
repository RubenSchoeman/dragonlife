// Clouds (CloudLayer, CloudMeshes; docs/design/clouds.md). Opaque,
// flat-shaded, coloured per face. Lit with a soft wrap so the shaded side
// stays a light grey. Near the camera they dither away (a dragon can fly into
// one). Their own, thinner fog, towards the sky colour behind them (the
// world's fog would wash out high clouds); far away they fade wholly into it,
// so they never pop in or out at the edge of the range.
shader_type spatial;
render_mode cull_back, shadows_disabled, specular_disabled;

// The sky's horizon and top colours and curve (SkyRig's ProceduralSkyMaterial).
uniform vec3 fog_color : source_color = vec3(0.62, 0.77, 0.93);
uniform vec3 sky_top : source_color = vec3(0.22, 0.42, 0.85);
uniform float sky_curve = 0.15;
// Start and end (m from the camera) of the fade into the sky.
uniform vec2 far_fade = vec2(3800.0, 5800.0);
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
	// The sky's colour in this direction, as ProceduralSkyMaterial draws it
	// (below the horizon: the horizon colour, like the world's fog there).
	vec3 eye = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	vec3 sky = fog_color;
	if (eye.y > 0.0) {
		float c = 1.0 - acos(clamp(eye.y, -1.0, 1.0)) / (PI * 0.5);
		sky = mix(fog_color, sky_top, clamp(1.0 - pow(1.0 - c, 1.0 / sky_curve), 0.0, 1.0));
	}
	float haze = 1.0 - exp(-dist * fog_density);
	float gone = smoothstep(far_fade.x, far_fade.y, dist);
	FOG = vec4(sky, 1.0 - (1.0 - haze) * (1.0 - gone));
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * lit / PI;
}
