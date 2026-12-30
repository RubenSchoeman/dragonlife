// Clouds (CloudLayer, CloudMeshes; docs/design/clouds.md). Opaque,
// flat-shaded, coloured per face. Lit with a soft wrap so the shaded side
// stays a light grey. Near the camera they dither away (a dragon can fly into
// one). Their own, thinner fog, towards the sky colour behind them (the
// world's fog would wash out high clouds); far away they fade wholly into it,
// so they never pop in or out at the edge of the range. A storm's clouds
// fade in and out the same way (`presence`), the last of them dithered away
// so nothing is left standing in front of the land.
shader_type spatial;
render_mode cull_back, shadows_disabled, specular_disabled;

#include "res://src/world/shaders/cloud_common.gdshaderinc"

// 1 fully there, 0 gone (a storm building up or dying away).
instance uniform float presence = 1.0;
// Share of the haze it gets (CloudDef.haze): a storm's base stays dark.
instance uniform float haze_ratio = 1.0;

void fragment() {
	if (cloud_near_gone(VERTEX, FRAGCOORD.xy)) {
		discard;
	}
	if (presence < 0.35 && presence / 0.35 <= bayer4(FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	vec4 fog = cloud_fog(VERTEX, INV_VIEW_MATRIX, haze_ratio);
	fog.a = 1.0 - (1.0 - fog.a) * presence;
	FOG = fog;
}
