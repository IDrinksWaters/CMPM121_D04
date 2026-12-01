extends "res://tests/test_case.gd"

# Ten by five: the head starts at (5, 2) heading right, and the wall is three ticks away.
const SMALL := "##########\n#........#\n#....@...#\n#........#\n##########"

# Fifteen by nine, with the head in the middle at (7, 4): room for a whole ring to close.
const WIDE := """###############
#.............#
#.............#
#.............#
#......@......#
#.............#
#.............#
#.............#
###############"""


func _session(settings: String, map := SMALL) -> Session:
	var text := "title = T\ngoal = 5\n%s\n[legend]\n# = wall\n. = floor\n@ = start\n" % settings
	var session := Session.for_level(Level.parse(text + "[map]\n" + map + "\n", "t.txt"))
	session.food = Vector2i(1, 1)  # out of the way unless a test moves it
	return session


func test_hunger_counts_down_every_tick() -> void:
	var session := _session("hunger = 10")
	session.begin()
	session.tick()
	session.tick()
	assert_eq(session.hunger, 8)
	assert_eq(session.hunger_max, 10)


func test_running_out_of_hunger_ends_the_run_as_starved() -> void:
	var session := _session("hunger = 3")
	session.begin()
	for i in 3:
		session.tick()
	assert_eq(session.state, Session.State.DORMANT)
	assert_true(session.starved)


func test_a_crash_is_not_starving() -> void:
	var session := _session("")
	session.board.tiles[Vector2i(6, 2)] = "wall"
	session.begin()
	session.tick()
	assert_eq(session.state, Session.State.DORMANT)
	assert_true(not session.starved)


func test_eating_refills_hunger() -> void:
	var session := _session("hunger = 3")
	session.begin()
	session.food = Vector2i(6, 2)
	session.tick()
	assert_eq(session.hunger, 3)
	session.food = Vector2i(1, 1)
	session.tick()
	session.tick()
	assert_eq(session.state, Session.State.PLAYING)
	assert_eq(session.hunger, 1)


func test_a_level_without_hunger_never_starves() -> void:
	var session := _session("")
	session.begin()
	session.tick()
	assert_eq(session.hunger, 0)
	assert_eq(session.state, Session.State.PLAYING)


func test_walls_close_in_on_schedule_but_not_on_or_near_the_dragon() -> void:
	var session := _session("close_every = 2\nclose_rings = 1")
	session.begin()
	session.tick()
	assert_eq(session.closed.size(), 0)
	session.tick()
	assert_true(session.closed.size() > 0)
	var head := session.dragon.body[0]
	for cell in session.closed:
		assert_true(session.board.is_solid(cell))
		assert_true(not session.dragon.body.has(cell))
		assert_true(absi(cell.x - head.x) + absi(cell.y - head.y) >= Session.CLOSE_SAFE_DISTANCE)


func test_a_whole_ring_closes_and_then_closing_stops() -> void:
	var session := _session("close_every = 1\nclose_rings = 1", WIDE)
	session._close_ring()
	assert_eq(session.closed.size(), 36)  # the ring just inside a 15 by 9 border
	session._close_ring()
	assert_eq(session.closed.size(), 36)


func test_food_on_a_closing_cell_moves_to_an_open_one() -> void:
	var session := _session("close_every = 1\nclose_rings = 1", WIDE)
	session.food = Vector2i(1, 1)
	session._close_ring()
	assert_true(session.food != Session.NO_FOOD)
	assert_true(not session.board.is_solid(session.food))
