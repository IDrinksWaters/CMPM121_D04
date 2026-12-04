class_name PowerupKinds
extends RefCounted

const KINDS := {
	"ember_breath": preload("res://core/powerups/ember_breath.gd"),
	"frost_coil": preload("res://core/powerups/frost_coil.gd"),
	"aurora_seed": preload("res://core/powerups/aurora_seed.gd"),
}


## A fresh power of this kind, or null if the name is not registered.
static func make(id: String) -> Powerup:
	if id not in KINDS:
		return null
	var kind: GDScript = KINDS[id]
	return kind.new()
