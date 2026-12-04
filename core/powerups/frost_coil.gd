## Lets the dragon collect one glowberry without adding any new growth.
class_name FrostCoil
extends Powerup


func _init() -> void:
	id = "frost_coil"
	title = "Frost Coil"
	hint = "No growth next berry"


func prevents_growth() -> bool:
	return true
