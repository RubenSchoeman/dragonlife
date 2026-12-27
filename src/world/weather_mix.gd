class_name WeatherMix
extends RefCounted
## The weather at one moment: a WeatherDef's numbers, or a blend of two
## (WeatherState). Plain values; lerp() blends, to_dict()/from_dict() for
## saves and the network. See docs/design/clouds.md, "Weather".

var cover := 1.0
var overcast := 0.0
var rain := 0.0
var sun := 1.0
var grey := 0.0
var fog := 1.0
## Cloud kind id -> weight multiplier (kinds not named: 1).
var kinds := {}


static func of(d: WeatherDef) -> WeatherMix:
	var m := WeatherMix.new()
	if d == null:
		return m
	m.cover = d.cover
	m.overcast = d.overcast
	m.rain = d.rain
	m.sun = d.sun
	m.grey = d.grey
	m.fog = d.fog
	for k: Variant in d.kinds:
		m.kinds[StringName(str(k))] = float(d.kinds[k])
	return m


## Weight multiplier of cloud kind `id`.
func kind(id: StringName) -> float:
	return float(kinds.get(id, 1.0))


func lerp(to: WeatherMix, t: float) -> WeatherMix:
	var m := WeatherMix.new()
	m.cover = lerpf(cover, to.cover, t)
	m.overcast = lerpf(overcast, to.overcast, t)
	m.rain = lerpf(rain, to.rain, t)
	m.sun = lerpf(sun, to.sun, t)
	m.grey = lerpf(grey, to.grey, t)
	m.fog = lerpf(fog, to.fog, t)
	for k: StringName in kinds:
		m.kinds[k] = lerpf(kind(k), to.kind(k), t)
	for k: StringName in to.kinds:
		m.kinds[k] = lerpf(kind(k), to.kind(k), t)
	return m


func to_dict() -> Dictionary:
	var k := {}
	for id: StringName in kinds:
		k[String(id)] = float(kinds[id])
	return {"cover": cover, "overcast": overcast, "rain": rain, "sun": sun, "grey": grey, "fog": fog, "kinds": k}


static func from_dict(d: Dictionary) -> WeatherMix:
	var m := WeatherMix.new()
	m.cover = float(d.get("cover", 1.0))
	m.overcast = float(d.get("overcast", 0.0))
	m.rain = float(d.get("rain", 0.0))
	m.sun = float(d.get("sun", 1.0))
	m.grey = float(d.get("grey", 0.0))
	m.fog = float(d.get("fog", 1.0))
	var k: Variant = d.get("kinds", {})
	if k is Dictionary:
		for id: Variant in k:
			m.kinds[StringName(str(id))] = float(k[id])
	return m
