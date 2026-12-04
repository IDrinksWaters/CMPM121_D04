## Engine adapter: keeps the clock, passes keys to the Session, and draws what it holds.
## It never decides rules: those live in core/session.gd.
extends Node3D

const LEVELS := [  # played in this order; add a file, add a line
	"res://levels/01_rockfall.txt",
	"res://levels/02_coil.txt",
	"res://levels/03_closing_hunger.txt",
]
const TICK_SECONDS := 0.1
const WALK_SECONDS := 0.5  # the walking sound starts again this often while running
const FONT_PATH := "res://assets/PressStart2P-Regular.ttf"  # pixel font, SIL OFL
const WAVE := "[wave amp=40.0 freq=4.0 connected=2]%s[/wave]"  # every word in the game waves
const SOUNDS := {  # what happened -> its sound file (names are case-sensitive on the web)
	"walk": "res://art/sfx/walk.wav",
	"death": "res://art/sfx/death.wav",
	"berry": "res://art/sfx/pickupberries.wav",
	"power": "res://art/sfx/powerUp.wav",
}
const CAMERA_OFFSET := Vector3(0, 11, 7.5)  # above and behind the head
const DIRECTIONS := {
	"ui_up": Vector2i.UP,
	"ui_down": Vector2i.DOWN,
	"ui_left": Vector2i.LEFT,
	"ui_right": Vector2i.RIGHT,
}
const WASD_DIRECTIONS := {
	KEY_W: Vector2i.UP,
	KEY_A: Vector2i.LEFT,
	KEY_S: Vector2i.DOWN,
	KEY_D: Vector2i.RIGHT,
}

static var level_index := 0  # survives a scene reload, so clearing a level moves on

var level: Level
var session: Session
var meshes := {}  # kit piece name -> Mesh, shared by everything that shows it (Flyweight)
var segments: Array[MeshInstance3D] = []
var placed_nodes := {}  # cell -> the mesh drawn there after the ground was built
var pickup_nodes := {}  # cell -> the icon of a power waiting on the floor
var powerup_icon := MeshInstance3D.new()  # floats over the head of a dragon holding a power
var camera := Camera3D.new()
var food_node := MeshInstance3D.new()
var score_label := RichTextLabel.new()
var message_label := RichTextLabel.new()  # BBCode, so words can wave
var font: Font
var sounds := {}  # sound name -> the AudioStreamPlayer that plays it
var zzz := Label3D.new()
var _clock := 0.0
var _walk_clock := WALK_SECONDS  # starts full, so the first step sounds at once
var _last_score := 0  # what the Session held last frame, to notice what just happened
var _last_state := Session.State.WAITING
var _held: Powerup = null


func _ready() -> void:
	meshes = Stage.load_kit()
	font = load(FONT_PATH)
	level = Level.load_file(LEVELS[level_index])
	if not level.errors.is_empty():
		push_error("\n".join(PackedStringArray(level.errors)))
	session = Session.for_level(level, randi())
	_build_stage()
	_build_pickups()
	_build_hud()
	_build_audio()
	_draw_dragon()
	_draw_food()
	_draw_status()


## Input arrives as events, so even a tap shorter than one frame is never missed.
func _unhandled_input(event: InputEvent) -> void:
	# Enter ends the pause after a run: a fresh scene means a fresh Session. Clearing
	# a level moves on to the next one; a dormant dragon tries the same level again.
	var over := session.state == Session.State.DORMANT or session.state == Session.State.CLEARED
	if over and event.is_action_pressed("ui_accept"):
		if session.state == Session.State.CLEARED:
			level_index = (level_index + 1) % LEVELS.size()
		get_tree().reload_current_scene()
		return
	for action in DIRECTIONS:
		if event.is_action_pressed(action):
			session.steer(DIRECTIONS[action])
			return
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		if event.is_command_or_control_pressed() or event.alt_pressed:
			return
		var direction: Vector2i = WASD_DIRECTIONS.get(event.physical_keycode, Vector2i.ZERO)
		if direction != Vector2i.ZERO:
			session.steer(direction)


func _process(delta: float) -> void:
	_clock += delta
	while _clock >= TICK_SECONDS:
		_clock -= TICK_SECONDS
		session.tick()
		_draw_dragon()
		_draw_food()
		_draw_placed(session.rocks, "rock", 8.0)
		_draw_placed(session.closed, "wall", -1.0)
		_prune_placed()
		_sync_pickups()
	_play_sounds(delta)
	_draw_status()
	_follow(delta)


## One player per sound. The walking sound is long, so it is restarted every second.
func _build_audio() -> void:
	for sound in SOUNDS:
		var player := AudioStreamPlayer.new()
		player.stream = load(SOUNDS[sound])
		add_child(player)
		sounds[sound] = player
	sounds["walk"].volume_db = -8.0
	_last_score = session.score
	_last_state = session.state


## The core never plays sounds. It only reports what is true (a score that went up, a
## state that changed, a power now held), and this compares that with the last frame.
func _play_sounds(delta: float) -> void:
	if session.score > _last_score:
		sounds["berry"].play()
	if session.powerup != null and session.powerup != _held:
		sounds["power"].play()
	if session.state == Session.State.DORMANT and _last_state != Session.State.DORMANT:
		sounds["death"].play()
	if session.state == Session.State.PLAYING:
		_walk_clock += delta
		if _walk_clock >= WALK_SECONDS:
			_walk_clock = 0.0
			sounds["walk"].play()  # restarting it cuts the clip off at one second
	else:
		sounds["walk"].stop()
		_walk_clock = WALK_SECONDS
	_last_score = session.score
	_last_state = session.state
	_held = session.powerup


## Sky, light, and tiles live in app/stage.gd; the camera follows the head.
func _build_stage() -> void:
	add_child(Stage.new(session.board.tiles, meshes))
	add_child(camera)
	food_node.mesh = meshes["food"]
	add_child(food_node)
	powerup_icon.scale = Vector3.ONE * 0.6
	add_child(powerup_icon)
	camera.position = _center(session.dragon.body[0]) + CAMERA_OFFSET


## Ease toward the head each frame, so the camera glides while the dragon steps.
func _follow(delta: float) -> void:
	var target := _center(session.dragon.body[0]) + CAMERA_OFFSET
	camera.position = camera.position.lerp(target, 1 - exp(-3 * delta))
	camera.look_at(camera.position - CAMERA_OFFSET)


## The score sits in a corner of the screen, on a layer above the 3D world.
func _build_hud() -> void:
	var layer := CanvasLayer.new()
	_style_label(score_label, 24)
	score_label.position = Vector2(16, 12)
	score_label.custom_minimum_size.x = 500  # a fit_content label needs a width to wrap in
	layer.add_child(score_label)
	_style_label(message_label, 20)
	message_label.set_anchors_preset(Control.PRESET_TOP_WIDE)  # a strip across the top
	message_label.offset_top = 124  # leave room for score, energy, and the power hint
	layer.add_child(message_label)
	add_child(layer)
	zzz.text = "Z z z"
	zzz.font = font
	zzz.font_size = 96
	zzz.pixel_size = 0.01
	zzz.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(zzz)


## One look for all text: the pixel font, BBCode on, and as tall as its text.
func _style_label(label: RichTextLabel, font_size: int) -> void:
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("normal_font", font)
	label.add_theme_font_size_override("normal_font_size", font_size)


## Setting text re-parses it, and the draw functions run often, so only on a change.
func _set_text(label: RichTextLabel, text: String) -> void:
	if label.text != text:
		label.text = text


func _draw_food() -> void:
	food_node.visible = session.food != Session.NO_FOOD
	food_node.position = _center(session.food)
	var text := "Eaten: %d / %d" % [session.score, session.goal]
	if session.hunger_max > 0:
		text += "\nEnergy: %s" % _energy_meter()
	if session.powerup != null:
		text += "\nPower: %s" % session.powerup.title
		if not session.powerup.hint.is_empty():
			text += "\n%s" % session.powerup.hint
	_set_text(score_label, WAVE % text)


## The hunger left, as ten steps. Round brackets, because [ starts a BBCode tag.
func _energy_meter() -> String:
	var filled := ceili(10.0 * session.hunger / session.hunger_max)
	return "(%s%s)" % ["#".repeat(filled), "-".repeat(10 - filled)]


## Rocks fall and walls close in during play, after the Stage drew the ground, so each
## new one gets a mesh of its own: a rock drops in from above, a wall rises from below.
## Neither leaves, so drawing each cell once is enough.
func _draw_placed(cells: Array[Vector2i], mesh_name: String, from_y: float) -> void:
	for cell in cells:
		if cell in placed_nodes:
			continue
		var node := MeshInstance3D.new()
		node.mesh = meshes[mesh_name]
		node.position = _center(cell)
		add_child(node)
		placed_nodes[cell] = node
		var move := create_tween()
		move.tween_property(node, "position:y", 0.0, 0.4).from(from_y).set_trans(Tween.TRANS_QUAD)


## An icon for every power lying on the floor. It pulses, so it reads as something to
## pick up. The model is named after the power, so a new power only needs a model.
func _build_pickups() -> void:
	for cell in session.pickups:
		var node := MeshInstance3D.new()
		node.mesh = meshes[session.pickups[cell]]
		node.position = _center(cell)
		add_child(node)
		pickup_nodes[cell] = node
		var flicker := node.create_tween().set_loops()
		flicker.tween_property(node, "scale", Vector3(1.0, 1.3, 1.0), 0.25)
		flicker.tween_property(node, "scale", Vector3(1.0, 0.9, 1.0), 0.25)


## Remove any pickup whose cell is no longer in the Session.
func _sync_pickups() -> void:
	for cell in pickup_nodes.keys():
		if cell not in session.pickups:
			pickup_nodes[cell].queue_free()
			pickup_nodes.erase(cell)


## A rock that was burned away is no longer in the Session, so its mesh shrinks and goes.
func _prune_placed() -> void:
	for cell in placed_nodes.keys():
		if cell in session.rocks or cell in session.closed:
			continue
		var node: MeshInstance3D = placed_nodes[cell]
		placed_nodes.erase(cell)
		var burn := node.create_tween()
		burn.tween_property(node, "scale", Vector3.ZERO, 0.25)
		burn.tween_callback(node.queue_free)


## What the player should read right now: how to start, or why the dragon is asleep.
func _draw_status() -> void:
	var dormant := session.state == Session.State.DORMANT
	zzz.visible = dormant
	powerup_icon.visible = session.powerup != null
	if session.powerup != null:
		var bob := 0.1 * sin(Time.get_ticks_msec() / 200.0)
		powerup_icon.mesh = meshes[session.powerup.id]
		powerup_icon.position = _center(session.dragon.body[0]) + Vector3(0, 1.1 + bob, 0)
	zzz.position = _center(session.dragon.body[0]) + Vector3(0, 1.4, 0)
	var message := ""
	match session.state:
		Session.State.WAITING:
			var intro := "%s\nEat %d glowberries\nUse WASD or arrow keys to start"
			message = "[center]%s[/center]" % (WAVE % (intro % [level.title, level.goal]))
		Session.State.CLEARED:
			var lines := PackedStringArray(
				[
					"Level cleared",
					level.title,
					"Glowberries eaten: %d" % session.score,
					"Press Enter for the next level",
				]
			)
			message = "[center]%s[/center]" % (WAVE % "\n".join(lines))
		Session.State.DORMANT:
			var lines := PackedStringArray(
				[
					"Dormant",
					"The dragon starved." if session.starved else "The dragon crashed.",
					"It sleeps to save its energy.",
					"Glowberries eaten: %d" % session.score,
					"Press Enter to wake up",
				]
			)
			message = "[center]%s[/center]" % (WAVE % "\n".join(lines))
	_set_text(message_label, message)


func _draw_dragon() -> void:
	var body := session.dragon.body
	while segments.size() < body.size():
		var segment := MeshInstance3D.new()
		add_child(segment)
		segments.append(segment)
	var placed := Kit.layout(body)
	for i in segments.size():
		var segment := segments[i]
		segment.visible = i < body.size()
		if not segment.visible:
			continue
		var cell := body[i]
		segment.mesh = meshes[Kit.Piece.keys()[placed[i][0]].to_lower()]
		segment.position = _center(cell)
		segment.scale.y = 0.5 if session.state == Session.State.DORMANT else 1.0  # sagging
		segment.rotation.y = placed[i][1] * PI / 2


func _center(cell: Vector2i) -> Vector3:
	return Vector3(cell.x + 0.5, 0, cell.y + 0.5)
