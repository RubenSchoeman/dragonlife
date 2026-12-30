// The overcast deck (WeatherLayer; docs/design/clouds.md, "Weather"): a
// grid round the camera, two lumpy layers (the underside hangs down, the top
// bulges up) shaped by noise in drift space, so it moves with the clouds.
// Holes open in it as `coverage` falls. Flat-shaded, two-sided.
shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_disabled;

#include "res://src/world/shaders/cloud_common.gdshaderinc"

uniform vec2 drift = vec2(0.0);
uniform float coverage = 1.0;
uniform float lump = 70.0;
uniform float thickness = 260.0;
uniform vec3 color_base : source_color = vec3(0.52, 0.54, 0.59);
uniform vec3 color_top : source_color = vec3(0.76, 0.78, 0.83);

varying vec3 v_world;
varying float v_top;
varying float v_lump;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
			mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

float deck_noise(vec2 q) {
	return vnoise(q / 900.0) * 0.65 + vnoise(q / 310.0 + 5.1) * 0.35;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float n = deck_noise(w.xz - drift);
	v_top = UV.x;
	v_lump = n;
	float off = v_top > 0.5 ? thickness * 0.5 + n * lump * 1.4 : -thickness * 0.5 - n * lump;
	VERTEX.y += off;
	v_world = w + vec3(0.0, off, 0.0);
}

void fragment() {
	if (cloud_near_gone(VERTEX, FRAGCOORD.xy)) {
		discard;
	}
	float hole = vnoise((v_world.xz - drift) / 1400.0 + 17.3);
	if (hole > coverage * 1.2 - 0.1) {
		discard;
	}
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(n, VERTEX) > 0.0) {
		n = -n;
	}
	NORMAL = n;
	// The sun hardly reaches the underside: shade its faces by which way
	// they lean, and the deepest lumps darker, so the low-poly shapes show.
	vec3 wn = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	float lean = 0.82 + 0.36 * clamp(dot(wn.xz, vec2(0.6, 0.8)) * mix(0.5, 2.5, v_top) + 0.5, 0.0, 1.0);
	// Underside: the deepest lumps darker. Top: the highest bulges brighter.
	float deep = v_top > 0.5 ? mix(0.8, 1.05, v_lump) : mix(1.0, 0.72, v_lump);
	ALBEDO = mix(color_base, color_top, v_top) * lean * deep;
	ROUGHNESS = 1.0;
	FOG = cloud_fog(VERTEX, INV_VIEW_MATRIX, 1.0);
}
