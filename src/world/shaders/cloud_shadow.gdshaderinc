// Cloud shadows (CloudLayer, CloudShadowMap; docs/design/clouds.md,
// "Shadows"). A point is projected up along the sun to the clouds' height
// and the shadow map is read there. Projected twice: first to a guessed
// height, then to the height the map holds at that spot.

// r = shadow opacity, g = blob height / height scale (drift space).
global uniform sampler2D cloud_shadow_map : filter_linear, repeat_disable, hint_default_black;
// xy = world x, z of the map corner (drift included), z = 1 / map size, w = height scale.
global uniform vec4 cloud_shadow_rect;
// xy = to-sun x / y and z / y, z = strength (0 = none), w = guessed height.
global uniform vec4 cloud_shadow_sun;

float cloud_shadow_at(vec3 p) {
	if (cloud_shadow_sun.z <= 0.0) {
		return 0.0;
	}
	vec2 q = p.xz + cloud_shadow_sun.xy * (cloud_shadow_sun.w - p.y);
	float h = texture(cloud_shadow_map, (q - cloud_shadow_rect.xy) * cloud_shadow_rect.z).g * cloud_shadow_rect.w;
	if (h <= p.y) {
		return 0.0;
	}
	q = p.xz + cloud_shadow_sun.xy * (h - p.y);
	vec2 uv = (q - cloud_shadow_rect.xy) * cloud_shadow_rect.z;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return 0.0;
	}
	return texture(cloud_shadow_map, uv).r * cloud_shadow_sun.z;
}

// Multiplier for ALBEDO at world point p with world normal n: darker in a
// cloud's shadow, most on faces turned to the sun (the others are in their
// own shade already).
float cloud_shadow_factor(vec3 p, vec3 n) {
	float s = cloud_shadow_at(p);
	if (s <= 0.0) {
		return 1.0;
	}
	vec3 to_sun = normalize(vec3(cloud_shadow_sun.x, 1.0, cloud_shadow_sun.y));
	float facing = clamp(dot(n, to_sun) * 1.5, 0.0, 1.0);
	return 1.0 - s * facing * 0.7;
}
