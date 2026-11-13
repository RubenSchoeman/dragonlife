shader_type spatial;
// Flat-shaded voxel terrain. Colours and surface height come from the world
// map textures (WorldMap; see docs/design/world.md, "Terrain colour").

// Set per mesh block by the voxel engine: which sides border a lower LOD.
uniform int u_transition_mask;

// rgb = ground colour (linear), a = surface height in metres.
global uniform sampler2D world_map_ground : filter_linear, repeat_disable;
// rgb = cliff colour (linear), a = normal.y below which faces count as cliff.
global uniform sampler2D world_map_cliff : filter_linear, repeat_disable;
// xy = world x,z of the map corner, z = 1 / map size in metres.
global uniform vec4 world_map_rect;

varying vec3 v_world_pos;

// Moves border vertices so neighbouring LODs meet without gaps (Transvoxel).
vec3 get_transvoxel_position(vec3 vertex_pos, vec4 fdata) {
	int idata = floatBitsToInt(fdata.a);
	int cell_border_mask = idata & 63;
	int vertex_border_mask = (idata >> 8) & 63;
	int m = u_transition_mask & cell_border_mask;
	float t = float(m != 0);
	t *= float((vertex_border_mask & ~u_transition_mask) == 0);
	return mix(vertex_pos, fdata.xyz, t);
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
	ALBEDO = mix(ground.rgb, cliff.rgb, max(steep, buried));
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
