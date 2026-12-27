// Clouds (CloudLayer, CloudMeshes; docs/design/clouds.md). Opaque,
// flat-shaded, coloured per face. Lit with a soft wrap so the shaded side
// stays a light grey. Near the camera they dither away (a dragon can fly into
// one). Their own, thinner fog, towards the sky colour behind them (the
// world's fog would wash out high clouds); far away they fade wholly into it,
// so they never pop in or out at the edge of the range.
shader_type spatial;
render_mode cull_back, shadows_disabled, specular_disabled;

#include "res://src/world/shaders/cloud_common.gdshaderinc"

void fragment() {
	if (cloud_near_gone(VERTEX, FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	FOG = cloud_fog(VERTEX, INV_VIEW_MATRIX);
}
