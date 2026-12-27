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

varying vec3 v_world_pos;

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
	float buried = smoothstep(5.0, 10.0, ground.a - v_world_pos.y);
	vec3 land = mix(ground.rgb, cliff.rgb, max(steep, buried));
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
	ALBEDO = land * cloud_shadow_factor(v_world_pos, world_n) * (1.0 - 0.3 * weather_wet);
	ROUGHNESS = 1.0 - 0.45 * weather_wet;
	SPECULAR = 0.1 + 0.25 * weather_wet;
}
