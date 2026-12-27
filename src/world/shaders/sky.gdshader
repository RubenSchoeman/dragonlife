// The sky (SkyRig): the procedural sky's horizon-to-top gradient (same
// formula as Godot's ProceduralSkyMaterial; cloud.gdshader copies it), a big
// low-poly sun with a glow, a big low-poly moon with flat craters, lit from
// the sun's side (phases), and stars at night. No TIME: the sky is only
// redrawn as the camera looks round. See docs/design/world.md, "Sky".
shader_type sky;
render_mode use_debanding;

uniform vec3 top_color : source_color = vec3(0.22, 0.42, 0.85);
uniform vec3 horizon_color : source_color = vec3(0.62, 0.77, 0.93);
uniform vec3 ground_horizon_color : source_color = vec3(0.62, 0.77, 0.93);
uniform vec3 ground_bottom_color : source_color = vec3(0.4, 0.5, 0.6);
uniform float sky_curve = 0.15;
uniform float ground_curve = 0.02;

// Unit vectors to the sun and the moon; angular radii (rad); how visible
// each is (0..1: below the horizon, daylight, cloud cover).
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.8);
uniform float sun_size = 0.06;
uniform float sun_vis = 1.0;
uniform vec3 moon_dir = vec3(0.0, -1.0, 0.0);
uniform vec3 moon_color : source_color = vec3(0.86, 0.89, 1.0);
uniform float moon_size = 0.05;
uniform float moon_vis = 0.0;
// How many stars show (0 by day .. 1 on a clear night).
uniform float stars = 0.0;

const float PI_F = 3.14159265359;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

// Disc coordinates of `eye` round `centre` in units of `size` (x, y), and
// whether it is in front (z > 0).
vec3 disc(vec3 eye, vec3 centre, float size) {
	vec3 t1 = normalize(cross(centre, abs(centre.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 t2 = cross(centre, t1);
	return vec3(dot(eye, t1) / size, dot(eye, t2) / size, dot(eye, centre));
}

// 1 inside a regular polygon of `sides` with circumradius 1 (flat-shaded look).
float polygon(vec2 p, float sides, float soft) {
	float a = atan(p.y, p.x);
	float seg = 2.0 * PI_F / sides;
	float edge = cos(PI_F / sides) / cos(mod(a, seg) - PI_F / sides);
	return 1.0 - smoothstep(edge - soft, edge, length(p));
}

void sky() {
	float v_angle = acos(clamp(EYEDIR.y, -1.0, 1.0));
	float c = 1.0 - v_angle / (PI_F * 0.5);
	vec3 col = mix(horizon_color, top_color, clamp(1.0 - pow(1.0 - c, 1.0 / sky_curve), 0.0, 1.0));
	float g = (v_angle - PI_F * 0.5) / (PI_F * 0.5);
	vec3 ground = mix(ground_horizon_color, ground_bottom_color, clamp(1.0 - pow(1.0 - g, 1.0 / ground_curve), 0.0, 1.0));
	col = mix(ground, col, step(0.0, EYEDIR.y));
	float above = smoothstep(-0.02, 0.04, EYEDIR.y);

	// Stars: one in a few hundred direction cells, twinkle-free, fading at the horizon.
	if (stars > 0.001) {
		vec3 cell = floor(EYEDIR * 220.0);
		float h = hash13(cell);
		if (h > 0.9965) {
			float d = length(EYEDIR * 220.0 - (cell + 0.5));
			float b = (1.0 - smoothstep(0.15, 0.45, d)) * (h - 0.9965) / 0.0035;
			col += vec3(0.8, 0.85, 1.0) * b * 1.6 * stars * smoothstep(0.05, 0.3, EYEDIR.y);
		}
	}

	// The moon: a 12-sided disc lit from the sun's side, with flat craters,
	// and a soft glow round it.
	if (moon_vis > 0.001) {
		float md = acos(clamp(dot(EYEDIR, moon_dir), -1.0, 1.0));
		col += moon_color * 0.07 * exp(-md * 9.0) * moon_vis * above;
		vec3 m = disc(EYEDIR, moon_dir, moon_size);
		if (m.z > 0.0 && length(m.xy) < 1.05) {
			float inside = polygon(m.xy, 12.0, 0.04);
			vec3 n = vec3(m.xy, sqrt(max(1.0 - dot(m.xy, m.xy), 0.0)));
			vec3 t1 = normalize(cross(moon_dir, abs(moon_dir.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
			vec3 t2 = cross(moon_dir, t1);
			vec3 l = vec3(dot(sun_dir, t1), dot(sun_dir, t2), -dot(sun_dir, moon_dir));
			float lit = smoothstep(-0.05, 0.12, dot(n, normalize(l)));
			float crater = 0.0;
			crater += 1.0 - step(0.28, length(m.xy - vec2(-0.3, 0.25)));
			crater += 1.0 - step(0.18, length(m.xy - vec2(0.35, -0.2)));
			crater += 1.0 - step(0.13, length(m.xy - vec2(0.1, 0.5)));
			crater += 1.0 - step(0.22, length(m.xy - vec2(-0.15, -0.45)));
			vec3 face = moon_color * (1.0 - 0.38 * min(crater, 1.0));
			// The dark side still hides the stars and the sky behind it.
			vec3 moon = mix(col * 0.6 + moon_color * 0.03, face * 0.95, lit);
			col = mix(col, moon, inside * moon_vis * above);
		}
	}

	// The sun: a 10-sided disc, very bright, with a wide warm glow.
	if (sun_vis > 0.001) {
		float sd = acos(clamp(dot(EYEDIR, sun_dir), -1.0, 1.0));
		col += sun_color * (0.35 * exp(-sd * 5.0) + 0.5 * exp(-sd * 22.0)) * sun_vis * above;
		vec3 s = disc(EYEDIR, sun_dir, sun_size);
		if (s.z > 0.0 && length(s.xy) < 1.05) {
			float inside = polygon(s.xy, 10.0, 0.05);
			vec3 core = mix(sun_color, vec3(1.0, 1.0, 0.92), smoothstep(0.7, 0.0, length(s.xy)));
			col = mix(col, core * 6.0, inside * sun_vis * above);
		}
	}
	COLOR = col;
}
