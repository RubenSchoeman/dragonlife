class_name CloudShadowMap
extends RefCounted
## Paints the shadow-casting clouds, seen from above, into a small image in
## drift space: R = shadow opacity, G = the blobs' height (G * HEIGHT_SCALE
## metres). cloud_shadow.gdshaderinc projects ground points up along the sun
## to that height and samples R. Plain; `paint` reads only its arguments, so
## it runs on a worker thread. See docs/design/clouds.md, "Shadows".

const RESOLUTION := 512
## Side (m) of the square painted round the camera.
const SIZE := 8192.0
const HEIGHT_SCALE := 4000.0
## Height (m) the shader first projects to, and the G of texels with no cloud.
const GUESS_HEIGHT := 700.0
## A blob's shadow is full out to this share of its radius, then fades.
const SOFT_FROM := 0.7


## Paints `specs` (only kinds that cast a shadow) into an image whose corner
## is drift-space x, z = `corner`.
static func paint(specs: Array, corner: Vector2, size: float = SIZE, res: int = RESOLUTION) -> Image:
	var opacity := PackedFloat32Array()
	opacity.resize(res * res)
	var height_sum := PackedFloat32Array()
	height_sum.resize(res * res)
	var weight := PackedFloat32Array()
	weight.resize(res * res)
	var texel := size / res
	for s: CloudSpec in specs:
		if not s.def.casts_shadow():
			continue
		for b in s.blob_centers.size():
			var c := s.to_drift(s.blob_centers[b])
			var rr := s.blob_radii[b]
			var radius := (rr.x + rr.z) * 0.5
			var strength := s.def.shadow * s.shadow_scale
			var h := c.y
			var cx := (c.x - corner.x) / texel
			var cz := (c.z - corner.y) / texel
			var rt := radius / texel
			# A texel's border ring stays clear (the shader clamps at the edge).
			var x0 := maxi(1, floori(cx - rt))
			var x1 := mini(res - 2, ceili(cx + rt))
			var z0 := maxi(1, floori(cz - rt))
			var z1 := mini(res - 2, ceili(cz + rt))
			for z in range(z0, z1 + 1):
				var dz := (z + 0.5 - cz) / rt
				for x in range(x0, x1 + 1):
					var dx := (x + 0.5 - cx) / rt
					var d := sqrt(dx * dx + dz * dz)
					if d >= 1.0:
						continue
					var o := strength * (1.0 - smoothstep(SOFT_FROM, 1.0, d))
					var i := z * res + x
					opacity[i] = maxf(opacity[i], o)
					height_sum[i] += h * o
					weight[i] += o
	var bytes := PackedByteArray()
	bytes.resize(res * res * 2)
	for i in res * res:
		bytes[i * 2] = clampi(roundi(opacity[i] * 255.0), 0, 255)
		var h := height_sum[i] / weight[i] if weight[i] > 0.0 else GUESS_HEIGHT
		bytes[i * 2 + 1] = clampi(roundi(h / HEIGHT_SCALE * 255.0), 0, 255)
	return Image.create_from_data(res, res, false, Image.FORMAT_RG8, bytes)


## Shadow opacity (0..1) the image holds at drift-space point x, z.
static func opacity_at(img: Image, corner: Vector2, x: float, z: float, size: float = SIZE) -> float:
	var res := img.get_width()
	var px := floori((x - corner.x) / size * res)
	var pz := floori((z - corner.y) / size * res)
	if px < 0 or pz < 0 or px >= res or pz >= res:
		return 0.0
	return img.get_pixel(px, pz).r
