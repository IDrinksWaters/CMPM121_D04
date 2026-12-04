extends "res://tests/test_case.gd"


## A level built from a legend and map written inline. Legend lines start on line 2,
## the blank line is 5, [map] is 6, and the first map row is line 7.
func _parse(map: String, legend := "# = wall\n. = floor\n@ = start\n") -> Level:
	return Level.parse("[legend]\n%s\n[map]\n%s\n" % [legend, map], "test.txt")


func _has_error(level: Level, prefix: String) -> bool:
	return level.errors.any(func(error: String) -> bool: return error.begins_with(prefix))


func _level_paths() -> Array[String]:
	var paths: Array[String] = []
	for file in DirAccess.get_files_at("res://levels"):
		if file.ends_with(".txt"):
			paths.append("res://levels/" + file)
	return paths


func test_the_legend_maps_characters_to_tile_kinds() -> void:
	var level := _parse("#####\n#.@.#\n#####")
	assert_eq(level.errors, [])
	assert_eq(level.size, Vector2i(5, 3))
	assert_eq(level.tiles[Vector2i(0, 0)], "wall")
	assert_eq(level.tiles[Vector2i(1, 1)], "floor")
	assert_eq(level.start, Vector2i(2, 1))
	assert_eq(level.tiles[level.start], "floor")


func test_settings_are_read_from_the_top_of_the_file() -> void:
	var text := "; a comment\ntitle = Tiny\ngoal = 3\nrock_every = 7\nrock_max = 2\n"
	text += "[legend]\n# = wall\n@ = start\n[map]\n#@#\n"
	var level := Level.parse(text, "test.txt")
	assert_eq(level.errors, [])
	assert_eq(level.title, "Tiny")
	assert_eq(level.goal, 3)
	assert_eq(level.rock_every, 7)
	assert_eq(level.rock_max, 2)


func test_a_ragged_row_names_the_file_and_line() -> void:
	var level := _parse("###\n#@\n###")
	assert_true(_has_error(level, "test.txt:8: this row is 2 wide but the first is 3"))


func test_a_character_missing_from_the_legend_names_its_line() -> void:
	var level := _parse("###\n#@x\n###")
	assert_true(_has_error(level, "test.txt:8: 'x' (column 3) is not in the legend"))


func test_an_unknown_tile_kind_in_the_legend_names_its_line() -> void:
	var level := _parse("###\n#@#\n###", "# = wall\n@ = start\n. = lava\n")
	assert_true(_has_error(level, "test.txt:4: 'lava' is not a tile kind"))


func test_a_map_without_a_start_is_an_error() -> void:
	var level := _parse("###\n#.#\n###")
	assert_true(_has_error(level, "test.txt: the map has no start"))


func test_a_second_start_is_an_error() -> void:
	var level := _parse("####\n#@@#\n####")
	assert_true(_has_error(level, "test.txt:8: a second start"))


func test_an_unknown_setting_is_an_error() -> void:
	var level := Level.parse("speed = 9\n[legend]\n@ = start\n[map]\n@\n", "test.txt")
	assert_true(_has_error(level, "test.txt:1: unknown setting 'speed'"))


func test_a_missing_file_is_an_error() -> void:
	var level := Level.load_file("res://levels/nope.txt")
	assert_true(_has_error(level, "res://levels/nope.txt: cannot open the file"))


func test_a_powerup_in_the_legend_puts_a_pickup_on_the_floor() -> void:
	var level := _parse("#####\n#@.^#\n#####", "# = wall\n. = floor\n@ = start\n^ = ember_breath\n")
	assert_eq(level.errors, [])
	assert_eq(level.pickups, {Vector2i(3, 1): "ember_breath"})
	assert_eq(level.tiles[Vector2i(3, 1)], "floor")


func test_a_start_inside_a_wall_is_not_clear() -> void:
	# The head is at x=1, but the dragon's body would need x=0, -1 and -2.
	assert_true(not _parse("####\n#@.#\n####").start_is_clear())
	assert_true(_parse("#######\n#...@.#\n#######").start_is_clear())


func test_a_sealed_off_pocket_is_reported() -> void:
	var level := _parse("#######\n#@.#..#\n#######")
	assert_eq(level.unreachable_cells(), [Vector2i(4, 1), Vector2i(5, 1)])


# Every file in levels/ is checked, so a new level is covered by adding the file.
func test_there_are_at_least_three_levels() -> void:
	assert_true(_level_paths().size() >= 3)


func test_every_level_file_parses_without_errors() -> void:
	for path in _level_paths():
		assert_eq([path, Level.load_file(path).errors], [path, []])


func test_every_level_has_a_clear_start() -> void:
	for path in _level_paths():
		assert_eq([path, Level.load_file(path).start_is_clear()], [path, true])


func test_every_level_can_be_fully_reached_from_the_start() -> void:
	for path in _level_paths():
		assert_eq([path, Level.load_file(path).unreachable_cells()], [path, []])
