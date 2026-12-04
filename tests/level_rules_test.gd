extends "res://tests/test_case.gd"

const ARENA := """title = Arena
goal = 5
rock_every = 3
rock_max = 2

[legend]
# = wall
. = floor
@ = start

[map]
##########
#........#
#....@...#
#........#
##########
"""


func _session(goal := 5) -> Session:
	var level := Level.parse(ARENA.replace("goal = 5", "goal = %d" % goal), "arena.txt")
	var session := Session.for_level(level)
	session.food = Vector2i(1, 1)  # out of the way unless a test moves it
	return session


func test_the_dragon_starts_where_the_level_says() -> void:
	var body: Array[Vector2i] = [Vector2i(5, 2), Vector2i(4, 2), Vector2i(3, 2), Vector2i(2, 2)]
	assert_eq(_session().dragon.body, body)


func test_the_session_uses_the_levels_map() -> void:
	var session := _session()
	assert_true(session.board.is_solid(Vector2i(0, 0)))
	assert_true(not session.board.is_solid(Vector2i(5, 2)))
	assert_eq(session.goal, 5)


func test_eating_the_goal_clears_the_level() -> void:
	var session := _session(1)
	session.begin()
	session.food = Vector2i(6, 2)
	session.tick()
	assert_eq(session.score, 1)
	assert_eq(session.state, Session.State.CLEARED)


func test_eating_less_than_the_goal_keeps_playing() -> void:
	var session := _session(5)
	session.begin()
	session.food = Vector2i(6, 2)
	session.tick()
	assert_eq(session.state, Session.State.PLAYING)


func test_a_cleared_session_stops_changing() -> void:
	var session := _session(1)
	session.begin()
	session.food = Vector2i(6, 2)
	session.tick()
	var frozen := session.dragon.body.duplicate()
	session.steer(Vector2i.UP)
	session.tick()
	assert_eq(session.dragon.body, frozen)
	assert_eq(session.state, Session.State.CLEARED)


func test_a_rock_falls_every_few_ticks() -> void:
	var session := _session()
	session.begin()
	session.tick()
	session.tick()
	assert_eq(session.rocks.size(), 0)
	session.tick()
	assert_eq(session.rocks.size(), 1)
	assert_true(session.board.is_solid(session.rocks[0]))


func test_a_rock_never_falls_near_the_head_or_on_the_dragon_or_food() -> void:
	var session := _session()
	session.begin()
	for i in 3:
		session.tick()
	var rock := session.rocks[0]
	var head := session.dragon.body[0]
	assert_true(absi(rock.x - head.x) + absi(rock.y - head.y) >= Session.ROCK_SAFE_DISTANCE)
	assert_true(not session.dragon.body.has(rock))
	assert_true(rock != session.food)


func test_the_number_of_rocks_is_capped() -> void:
	# The smaller arena has only one eligible cell after excluding the food.
	var wide := ARENA.replace("##########", "##############")
	wide = wide.replace("#........#", "#............#").replace("#....@...#", "#....@.......#")
	var session := Session.for_level(Level.parse(wide, "wide_arena.txt"))
	session.food = Vector2i(1, 1)
	for i in 6:
		session._drop_rock()
	assert_eq(session.rocks.size(), 2)


func test_hitting_a_rock_ends_the_run() -> void:
	var session := _session()
	session.board.tiles[Vector2i(6, 2)] = "rock"
	session.begin()
	session.tick()
	assert_eq(session.state, Session.State.DORMANT)


func test_a_plain_session_has_no_rocks() -> void:
	var session := Session.new(Vector2i(12, 12))
	session.begin()
	for i in 4:
		session.tick()
	assert_eq(session.rocks.size(), 0)
