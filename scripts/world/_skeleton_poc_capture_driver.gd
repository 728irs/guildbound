extends Node
## Capture-only autopilot for _skeleton_poc.gd: cycles idle -> walk ->
## skin-swap-mid-walk -> extreme-rotation gap demo on a timer, so a clip
## can be recorded headless. Not part of the experiment itself.

@onready var _poc := get_parent()
var _t := 0.0


func _process(delta: float) -> void:
	_t += delta
	if _t < 2.0:
		_poc._mode = "idle"
	elif _t < 5.0:
		_poc._mode = "walk"
	elif _t < 5.1:
		_poc._apply_skin("lyra")
	elif _t < 8.0:
		_poc._mode = "walk"
	elif _t < 8.1:
		_poc._apply_skin("kael")
	elif _t < 11.0:
		_poc._mode = "extreme"
	else:
		get_tree().quit()
	_poc._refresh_hud()
