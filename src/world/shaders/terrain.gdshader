shader_type spatial;
// Flat-shaded voxel terrain. Colour by slope and height for now; biome colours
// come from the world map (see docs/design/world.md).

// Set per mesh block by the voxel engine: which sides border a lower LOD.
uniform int u_transition_mask;

uniform vec3 u_ground_color : source_color = vec3(0.33, 0.52, 0.25);
uniform vec3 u_cliff_color : source_color = vec3(0.42, 0.40, 0.38);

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

	float steep = 1.0 - smoothstep(0.55, 0.75, world_n.y);
	ALBEDO = mix(u_ground_color, u_cliff_color, steep);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
