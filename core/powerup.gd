class_name Powerup
extends RefCounted

var id := ""  # its key in PowerupKinds, and the name of the model drawn for it
var title := ""  # what the player reads on screen
var charges := 1  # how many times it can be used; at zero the Session lets it go


## Would this power clear a tile of this kind out of the way, so the dragon does not
## crash into it? The Session does the clearing and counts the charge.
func clears(_kind: String) -> bool:
	return false
