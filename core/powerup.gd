class_name Powerup
extends RefCounted

var id := ""  # its key in PowerupKinds, and the name of the model drawn for it
var title := ""  # what the player reads on screen
var charges := 1  # how many times it can be used; at zero the Session lets it go
var hint := ""  # optional player-facing description


## Would this power clear a tile of this kind out of the way, so the dragon does not
## crash into it? The Session does the clearing and counts the charge.
func clears(_kind: String) -> bool:
	return false


## Can the dragon eat its next glowberry without adding any length?
func prevents_growth() -> bool:
	return false


## Does the power refill energy when the dragon would starve?
func rescues_hunger() -> bool:
	return false
