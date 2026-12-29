shader_type spatial;
// Flat-shaded voxel terrain. Colours and surface height come from the world
// map textures (WorldMap; see docs/design/world.md, "Terrain colour").

// Set per mesh block by the voxel engine: which sides border a lower LOD.
uniform int u_transition_mask;

// rgb = ground colour (linear), a = surface height in metres.
global uniform sampler2D world_map_ground : filter_linear, repeat_disable;
// rgb = cliff colour (linear), a = normal.y below which faces count as cliff.
global uniform sampler2D world_map_cliff : filter_linear, repeat_disable;
// Ancient trees (AncientTreeSites), painted on the terrain they are built
// into: bark, with moss on the wood's upper side (they are leafless).
// leaf: rgb = moss colour, a = 1 where a tree stands. bark: rgb = bark
// colour. info: g = height (world y) under which it is ground.
global uniform sampler2D world_map_tree_leaf : filter_linear, repeat_disable, hint_default_black;
global uniform sampler2D world_map_tree_bark : filter_linear, repeat_disable, hint_default_black;
global uniform sampler2D world_map_tree_info : filter_linear, repeat_disable, hint_default_black;
// xy = world x,z of the map corner, z = 1 / map size in metres.
global uniform vec4 world_map_rect;

#include "res://src/world/shaders/cloud_shadow.gdshaderinc"
#include "res://src/world/shaders/scorch.gdshaderinc"

// 0 dry .. 1 soaked (WeatherLayer): darker, a little shiny.
global uniform float weather_wet;
// The local player's night vision (NightVision): 0 off .. 1 full; gives
// cave faces their sky light back (docs/design/night_vision.md).
global uniform float night_vision;

varying vec3 v_world_pos;
// Underground (docs/design/caves.md, "Darkness"): 0 open .. 1 no sun and no
// sky light on this face. Other lights (glows, fire, crystals) still light it.
varying float v_dark;
varying float v_wet;

// Caves: faces deeper than these (m) below the map's surface height lose the
// sun and sky. Starts deeper than the colour (the map's height is coarse, so
// steep slopes at the surface can read a few metres low).
const float DARK_FROM = 8.0;
const float DARK_TO = 20.0;
// How much sky light is left deep in a cave (a little, so shapes still read).
const float CAVE_AMBIENT = 0.04;
// Depth bands on cave walls: height (m) of a band.
const float BAND = 3.5;

float hash1(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

// Cave rock coloured by which way the face looks and how deep it is:
// floor dusty and browner, walls in strata, ceiling darker and cooler.
vec3 cave_rock(vec3 cliff, vec3 pos, vec3 n, float depth) {
	float wobble = sin(pos.x * 0.07 + pos.z * 0.03) * 1.1 + sin(pos.z * 0.09 - pos.x * 0.05) * 0.7;
	float band = floor((pos.y + wobble) / BAND);
	float h = hash1(band);
	vec3 wall = cliff * mix(0.6, 1.3, h);
	// Every few bands a thin pale or dark seam.
	wall = mix(wall, cliff * (h > 0.5 ? 1.45 : 0.45), step(0.86, hash1(band + 31.7)) * 0.7);
	vec3 floor_c = mix(cliff * 0.7, vec3(0.22, 0.15, 0.09), 0.55);
	vec3 ceil_c = cliff * vec3(0.52, 0.56, 0.64);
	vec3 c = wall;
	c = mix(c, floor_c, smoothstep(0.45, 0.75, n.y));
	c = mix(c, ceil_c, smoothstep(-0.35, -0.65, n.y));
	// Deep rock: darker and redder past about 60 m down.
	float deep = smoothstep(50.0, 110.0, depth);
	return mix(c, c * vec3(0.85, 0.55, 0.45), deep);
}

// Moves border vertices so neighbouring LODs meet without gaps (Transvoxel).
// Same as the voxel add-on's own shader (Voxel Tools 1.7).
vec3 get_transvoxel_position(vec3 vertex_pos, vec4 fdata) {
	int idata = floatBitsToInt(fdata.a);
	int transition_mask = u_transition_mask & 0xff;
	int cell_border_mask = idata & 63;
	int vertex_border_mask = (idata >> 8) & 63;
	int m = transition_mask & cell_border_mask;
	float t = float(m != 0);
	t *= float((vertex_border_mask & ~transition_mask) == 0);
	vec3 pos = mix(vertex_pos, fdata.xyz, t);
	// The transition strips are in the same mesh as the block. A strip whose
	// side has no lower-detail neighbour must vanish: all its vertices go to
	// one point so its triangles are degenerate. Without this the strips
	// poke through the ground along block borders as thin dark dashes.
	int itransition = (idata >> 16) & 0xff;
	pos *= float(itransition == 0 || (itransition & transition_mask) != 0);
	return pos;
}

void vertex() {
	VERTEX = get_transvoxel_position(VERTEX, CUSTOM0);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Flat shading: face normal from screen-space derivatives.
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(n, VERTEX) > 0.0) {
		n = -n;
	}
	NORMAL = n;
	vec3 world_n = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;

	vec2 uv = (v_world_pos.xz - world_map_rect.xy) * world_map_rect.z;
	vec4 ground = texture(world_map_ground, uv);
	vec4 cliff = texture(world_map_cliff, uv);
	// Cliff colour on steep faces and below the surface (cave walls, dug tunnels).
	float steep = 1.0 - smoothstep(cliff.a - 0.1, cliff.a + 0.1, world_n.y);
	float depth = ground.a - v_world_pos.y;
	float buried = smoothstep(5.0, 10.0, depth);
	vec3 land = mix(ground.rgb, cliff.rgb, steep);
	land = mix(land, cave_rock(cliff.rgb, v_world_pos, world_n, depth), buried);
	v_dark = smoothstep(DARK_FROM, DARK_TO, depth);
	vec4 leaf = texture(world_map_tree_leaf, uv);
	if (leaf.a > 0.001) {
		vec4 bark = texture(world_map_tree_bark, uv);
		vec4 info = texture(world_map_tree_info, uv);
		// Normalise by the mask: the edge texels blend with empty ones.
		vec3 leaf_rgb = leaf.rgb / leaf.a;
		vec3 bark_rgb = bark.rgb / leaf.a;
		float above = v_world_pos.y - max(ground.a, info.g / leaf.a);
		float tree = leaf.a * smoothstep(1.5, 4.0, above);
		// Moss on the tops of limbs and on the crown floor, bark elsewhere.
		float moss = 0.65 * smoothstep(0.8, 0.97, world_n.y);
		land = mix(land, mix(bark_rgb, leaf_rgb, moss), tree);
	}
	// Charred ground (wildfire): black ash on open ground, blotchy, fading
	// back over days. Not on cliffs or underground.
	float burnt = scorch_at(v_world_pos.xz).x * smoothstep(0.35, 0.7, world_n.y) * (1.0 - buried);
	if (burnt > 0.003) {
		vec2 cell = floor(v_world_pos.xz * 1.5);
		float n = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
		vec3 ash = mix(vec3(0.008, 0.007, 0.006), vec3(0.05, 0.045, 0.04), n * n * n);
		land = mix(land, ash, clamp(burnt * 1.15, 0.0, 1.0));
	}
	// Rain wets only open ground.
	v_wet = weather_wet * (1.0 - buried);
	ALBEDO = land * cloud_shadow_factor(v_world_pos, world_n) * (1.0 - 0.3 * v_wet);
	ROUGHNESS = 1.0 - 0.45 * v_wet;
	SPECULAR = 0.1 + 0.25 * v_wet;
	// Sky light fades out underground (ambient only: AO_LIGHT_AFFECT = 0).
	AO = mix(1.0, mix(CAVE_AMBIENT, 1.0, night_vision), v_dark);
	AO_LIGHT_AFFECT = 0.0;
}

// Lambert diffuse and a soft highlight. The sun (the only directional light)
// does not reach underground faces; every other light does.
void light() {
	float lit = LIGHT_IS_DIRECTIONAL ? 1.0 - v_dark : 1.0;
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / PI * lit;
	float gloss = mix(8.0, 40.0, v_wet);
	float spec = pow(clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0), gloss) * (0.04 + 0.25 * v_wet);
	SPECULAR_LIGHT += spec * ndl * ATTENUATION * LIGHT_COLOR * lit;
}
