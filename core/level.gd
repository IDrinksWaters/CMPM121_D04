## A level read from a text file (see levels/): settings, a legend that maps one
## character to one tile kind, then a map with one character per cell. Parsing never
## throws; it collects `errors`, each naming the file and line, so a typo is easy to find.
class_name Level
extends RefCounted

const START := "start"  # legend word: a floor cell where the dragon's head begins
const NO_START := Vector2i(-1, -1)
const NUMBER_SETTINGS := ["goal", "rock_every", "rock_max", "hunger", "close_every", "close_rings"]
const STEPS := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

var source := ""  # the file this came from, for error messages
var title := ""
var goal := 1  # glowberries to eat to clear the level
var rock_every := 0
var rock_max := 0
var hunger := 0
var close_every := 0
var close_rings := 0
var pickups := {}  # Vector2i cell -> powerup id, waiting on the floor
var size := Vector2i.ZERO
var tiles := {}  # Vector2i cell -> tile kind name
var start := NO_START  # where the dragon's head begins
var errors: Array[String] = []


static func parse(text: String, source_name := "level") -> Level:
	var level := Level.new()
	level.source = source_name
	level._read(text)
	return level


static func load_file(path: String) -> Level:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		var missing := Level.new()
		missing.source = path
		missing._fail_file("cannot open the file")
		return missing
	return parse(file.get_as_text(), path)


## A fresh Board for one run, so rocks that fall never change the Level itself.
func make_board() -> Board:
	var board := Board.new()
	board.size = size
	board.tiles = tiles.duplicate()
	return board


## The cells a new dragon covers, head first, lying to the left of the start (it
## starts heading right). The default length matches Dragon's.
func dragon_cells(length := 4) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for i in length:
		cells.append(start - Vector2i.RIGHT * i)
	return cells


## Playable means the dragon does not begin inside a wall.
func start_is_clear() -> bool:
	var board := make_board()
	for cell in dragon_cells():
		if board.is_solid(cell):
			return false
	return true


## Open cells the dragon can never reach from the start: food could land there and
## make the level impossible to clear, so a good level has none.
func unreachable_cells() -> Array[Vector2i]:
	var board := make_board()
	var seen := {start: true}
	var frontier: Array[Vector2i] = [start]
	while not frontier.is_empty():
		var current: Vector2i = frontier.pop_back()
		for step in STEPS:
			var next: Vector2i = current + step
			if next not in seen and not board.is_solid(next):
				seen[next] = true
				frontier.append(next)
	var missed: Array[Vector2i] = []
	for cell in tiles:
		if not board.is_solid(cell) and cell not in seen:
			missed.append(cell)
	return missed


func _read(text: String) -> void:
	var section := "settings"
	var legend := {}  # character -> tile kind name, or START
	var rows: Array[String] = []
	var row_lines: Array[int] = []
	var lines := text.split("\n")
	for i in lines.size():
		var line := lines[i].trim_suffix("\r")
		if line == "[legend]" or line == "[map]":
			section = line.substr(1, line.length() - 2)
		elif section == "map":
			if not line.strip_edges().is_empty():  # a row may use any character but space
				rows.append(line)
				row_lines.append(i + 1)
		elif line.strip_edges().is_empty() or line.begins_with(";"):
			continue  # blank lines and ; comments
		elif section == "legend":
			_read_legend_line(line, i + 1, legend)
		else:
			_read_setting(line, i + 1)
	_build_tiles(legend, rows, row_lines)


func _read_setting(line: String, number: int) -> void:
	var parts := line.split("=", true, 1)
	if parts.size() < 2:
		_fail(number, "expected 'setting = value', got '%s'" % line)
		return
	var key := parts[0].strip_edges()
	var value := parts[1].strip_edges()
	if key == "title":
		title = value
	elif key in NUMBER_SETTINGS:
		if value.is_valid_int() and int(value) >= 0:
			set(key, int(value))
		else:
			_fail(number, "%s must be a whole number, got '%s'" % [key, value])
	else:
		_fail(number, "unknown setting '%s'" % key)


## A legend line is the character, an equals sign, and a tile kind: "# = wall".
func _read_legend_line(line: String, number: int, legend: Dictionary) -> void:
	var glyph := line.substr(0, 1)
	var rest := line.substr(1).strip_edges()
	if glyph == " " or not rest.begins_with("="):
		_fail(number, "legend lines look like '# = wall', got '%s'" % line)
		return
	var kind := rest.substr(1).strip_edges()
	if kind != START and kind not in Board.TILES and kind not in PowerupKinds.KINDS:
		var names: Array = Board.TILES.keys() + PowerupKinds.KINDS.keys() + [START]
		var known := ", ".join(PackedStringArray(names))
		_fail(number, "'%s' is not a tile kind or powerup (known: %s)" % [kind, known])
	elif glyph in legend:
		_fail(number, "'%s' is already in the legend" % glyph)
	else:
		legend[glyph] = kind


func _build_tiles(legend: Dictionary, rows: Array[String], row_lines: Array[int]) -> void:
	if rows.is_empty():
		_fail_file("the [map] section has no rows")
		return
	size = Vector2i(rows[0].length(), rows.size())
	for y in rows.size():
		var row := rows[y]
		if row.length() != size.x:
			var wrong := "this row is %d wide but the first is %d" % [row.length(), size.x]
			_fail(row_lines[y], wrong)
			continue
		for x in row.length():
			var glyph := row.substr(x, 1)
			if glyph not in legend:
				_fail(row_lines[y], "'%s' (column %d) is not in the legend" % [glyph, x + 1])
				continue
			var cell := Vector2i(x, y)
			if legend[glyph] == START:
				if start != NO_START:
					_fail(row_lines[y], "a second start; the map needs exactly one")
				start = cell
				tiles[cell] = "floor"
			elif legend[glyph] in PowerupKinds.KINDS:
				tiles[cell] = "floor"  # a powerup lies on the floor until the head takes it
				pickups[cell] = legend[glyph]
			else:
				tiles[cell] = legend[glyph]
	if start == NO_START:
		_fail_file("the map has no start; add '@ = start' to the legend and put @ on it")
	if goal < 1:
		_fail_file("goal must be at least 1")


func _fail(number: int, message: String) -> void:
	errors.append("%s:%d: %s" % [source, number, message])


func _fail_file(message: String) -> void:
	errors.append("%s: %s" % [source, message])
