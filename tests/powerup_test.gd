extends "res://tests/test_case.gd"

# Ten by five: the head starts at (5, 2) heading right, and the flame waits at (6, 2).
const MAP := "##########\n#........#\n#....@^..#\n#........#\n##########"


func _session() -> Session:
	var text := "title = T\ngoal = 5\n[legend]\n# = wall\n. = floor\n@ = start\n"
	text += "^ = ember_breath\n[map]\n%s\n" % MAP
	var session := Session.for_level(Level.parse(text, "t.txt"))
	session.food = Vector2i(1, 1)  # out of the way
	return session


## A session with no pickup on the floor and Ember Breath already held.
func _breathing() -> Session:
	var session := _session()
	session.pickups.clear()
	session.powerup = EmberBreath.new()
	return session


func test_the_registry_makes_powers_by_name() -> void:
	assert_true(PowerupKinds.make("ember_breath") is EmberBreath)
	assert_eq(PowerupKinds.make("no_such_power"), null)


func test_the_head_takes_a_pickup_and_holds_the_power() -> void:
	var session := _session()
	session.begin()
	session.tick()
	assert_true(session.powerup is EmberBreath)
	assert_eq(session.pickups.size(), 0)


func test_food_never_lands_on_a_pickup() -> void:
	var session := _session()
	for i in 60:
		session.place_food()
		assert_true(session.food != Vector2i(6, 2))


func test_ember_breath_burns_away_a_rock_and_the_dragon_carries_on() -> void:
	var session := _breathing()
	session.board.tiles[Vector2i(6, 2)] = "rock"
	session.rocks.append(Vector2i(6, 2))
	session.begin()
	session.tick()
	assert_eq(session.state, Session.State.PLAYING)
	assert_eq(session.dragon.body[0], Vector2i(6, 2))
	assert_eq(session.board.kind_at(Vector2i(6, 2)), "floor")
	assert_eq(session.rocks.size(), 0)


func test_ember_breath_is_spent_after_one_rock() -> void:
	var session := _breathing()
	for cell in [Vector2i(6, 2), Vector2i(7, 2)]:
		session.board.tiles[cell] = "rock"
		session.rocks.append(cell)
	session.begin()
	session.tick()
	assert_eq(session.powerup, null)
	session.tick()
	assert_eq(session.state, Session.State.DORMANT)


func test_ember_breath_does_not_burn_a_wall() -> void:
	var session := _breathing()
	session.board.tiles[Vector2i(6, 2)] = "wall"
	session.begin()
	session.tick()
	assert_eq(session.state, Session.State.DORMANT)
	assert_true(session.powerup is EmberBreath)  # nothing was burned, so nothing was spent


func test_level_one_has_flames_to_pick_up() -> void:
	var level := Level.load_file("res://levels/01_rockfall.txt")
	assert_true(not level.pickups.is_empty())


func test_the_coil_pickup_prevents_only_the_next_berrys_growth() -> void:
	var level := Level.load_file("res://levels/02_coil.txt")
	var session := Session.for_level(level)
	session.food = Vector2i(8, 2)
	session.hunger_max = 10
	session.hunger = 5
	var start_size := session.dragon.body.size()
	session.begin()
	for step in 3:
		session.tick()
	assert_true(session.powerup is FrostCoil)
	assert_true(Vector2i(7, 2) not in session.pickups)
	session.tick()
	assert_eq(session.score, 1)
	assert_eq(session.hunger, 10)
	assert_eq(session.dragon.body.size(), start_size)
	assert_eq(session.powerup, null)
	session.food = Vector2i(9, 2)
	session.tick()
	assert_eq(session.dragon.body.size(), start_size + 1)


func test_aurora_seed_refills_energy_once_before_starvation() -> void:
	var level := Level.load_file("res://levels/03_closing_hunger.txt")
	var session := Session.for_level(level)
	session.food = Vector2i(1, 1)
	session.begin()
	for step in 3:
		session.tick()
	assert_true(session.powerup is AuroraSeed)
	assert_true(Vector2i(7, 8) not in session.pickups)
	session.hunger = 1
	session.tick()
	assert_eq(session.hunger, session.hunger_max)
	assert_eq(session.state, Session.State.PLAYING)
	assert_eq(session.powerup, null)
	assert_eq(session.score, 0)
	session.hunger = 1
	session.tick()
	assert_eq(session.state, Session.State.DORMANT)
	assert_true(session.starved)


func test_a_last_tick_berry_saves_the_aurora_seed_for_later() -> void:
	var session := _session()
	session.pickups.clear()
	session.powerup = AuroraSeed.new()
	session.hunger_max = 10
	session.hunger = 1
	session.food = Vector2i(6, 2)
	session.begin()
	session.tick()
	assert_eq(session.hunger, 10)
	assert_true(session.powerup is AuroraSeed)
