shader_type spatial;
// Cave decorations (CaveDecorLayer). Always deep underground, so lit as the
// cave walls are (terrain.gdshader): no sun, a little sky light, every other
// light (glows, fire, crystals) in full. docs/design/caves.md, "Decor".

uniform vec3 albedo : source_color = vec3(0.5);
uniform vec3 glow : source_color = vec3(0.0);
uniform float glow_energy = 0.0;
// The local player's night vision (docs/design/night_vision.md).
global uniform float night_vision;
// As terrain.gdshader's CAVE_AMBIENT.
const float CAVE_AMBIENT = 0.04;

void fragment() {
	ALBEDO = albedo;
	ROUGHNESS = glow_energy > 0.0 ? 0.35 : 0.9;
	EMISSION = glow * glow_energy;
	AO = mix(CAVE_AMBIENT, 1.0, night_vision);
	AO_LIGHT_AFFECT = 0.0;
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
