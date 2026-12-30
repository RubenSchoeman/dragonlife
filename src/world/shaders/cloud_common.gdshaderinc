// Shared by cloud.gdshader and cloud_deck.gdshader: the near dither, the
// haze and far fade into the sky colour behind (as ProceduralSkyMaterial
// draws it), and the soft wrap lighting. CloudLayer sets the uniforms.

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

// True when a fragment this near the camera should be dithered away.
bool cloud_near_gone(vec3 view_vertex, vec2 fragcoord) {
	float fade = smoothstep(near_fade.x, near_fade.y, length(view_vertex));
	return fade < 1.0 && fade <= bayer4(fragcoord);
}

// FOG for a fragment at view-space `view_vertex`; `haze_share` thins the
// haze (not the far fade).
vec4 cloud_fog(vec3 view_vertex, mat4 inv_view, float haze_share) {
	float dist = length(view_vertex);
	// Below the horizon: the horizon colour, like the world's fog there.
	vec3 eye = normalize((inv_view * vec4(view_vertex, 0.0)).xyz);
	vec3 sky = fog_color;
	if (eye.y > 0.0) {
		float c = 1.0 - acos(clamp(eye.y, -1.0, 1.0)) / (PI * 0.5);
		sky = mix(fog_color, sky_top, clamp(1.0 - pow(1.0 - c, 1.0 / sky_curve), 0.0, 1.0));
	}
	float haze = 1.0 - exp(-dist * fog_density * haze_share);
	float gone = smoothstep(far_fade.x, far_fade.y, dist);
	return vec4(sky, 1.0 - (1.0 - haze) * (1.0 - gone));
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * lit / PI;
}
