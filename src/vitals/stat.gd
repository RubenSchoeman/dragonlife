class_name Stat
extends RefCounted
## One vital value between 0 and a maximum (health, food, ...).

var value := 0.0
var max_value := 100.0


func _init(p_max: float = 100.0, p_value: float = -1.0) -> void:
	max_value = maxf(p_max, 0.001)
	value = max_value if p_value < 0.0 else clampf(p_value, 0.0, max_value)


## Changes the value by `amount`, kept within 0..max. Returns the change made.
func add(amount: float) -> float:
	var old := value
	value = clampf(value + amount, 0.0, max_value)
	return value - old


func set_value(v: float) -> void:
	value = clampf(v, 0.0, max_value)


func fill() -> void:
	value = max_value


func fraction() -> float:
	return value / max_value


func is_empty() -> bool:
	return value <= 0.0


func is_full() -> bool:
	return value >= max_value
