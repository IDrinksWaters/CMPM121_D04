## Refills the dragon's energy once, just before it would starve.
class_name AuroraSeed
extends Powerup


func _init() -> void:
	id = "aurora_seed"
	title = "Aurora Seed"
	hint = "Refills empty energy"


func rescues_hunger() -> bool:
	return true
