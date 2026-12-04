## Burns away the next rock the dragon would hit just once!!!
class_name EmberBreath
extends Powerup


func _init() -> void:
	id = "ember_breath"
	title = "Ember Breath"
	charges = 1


func clears(kind: String) -> bool:
	return kind == "rock"
