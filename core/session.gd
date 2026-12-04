## One run at the game: the board and the dragon on it, from the first tick until the
## run ends. Rules that involve more than the dragon (food, score, what the dragon can
## run into) belong here, so Dragon stays about movement and app/ only draws.
class_name Session
extends RefCounted

## WAITING: nothing moves until the first arrow key. PLAYING: ticks move the dragon.
## DORMANT: the run is over; the dragon sleeps to save its energy.
## CLEARED: the level's goal was reached.
enum State { WAITING, PLAYING, DORMANT, CLEARED }

const GROWTH_PER_FOOD := 3  # cells the body gains per bite
const NO_FOOD := Vector2i(-1, -1)  # off the board: "there is no food right now"
const ROCK_SAFE_DISTANCE := 5  # a rock never falls within this many steps of the head
const CLOSE_SAFE_DISTANCE := 3  # walls never close this near the head (or on the body)

var board: Board
var dragon: Dragon
var state := State.WAITING
var food := NO_FOOD
var score := 0  # how many glowberries have been eaten
var goal := 0  # glowberries that clear the level; 0 means play forever
var rocks: Array[Vector2i] = []  # cells where a rock has fallen, oldest first
var closed: Array[Vector2i] = []  # floor cells that closing walls have turned into wall
var pickups := {}  # cell -> powerup id, lying on the floor until the head takes it
var powerup: Powerup = null  # the power the dragon holds, if any
var hunger := 0  # ticks left before the dragon starves
var hunger_max := 0  # ticks a glowberry buys; 0 means the dragon never starves
var starved := false  # true if the run ended because hunger ran out, not a crash

var _grid_size: Vector2i
var _rng := RandomNumberGenerator.new()
var _rock_rng := RandomNumberGenerator.new()  # its own stream, so rocks never move the food
var _pending_growth := 0  # growth still owed from bites already taken
var _rock_every := 0  # ticks between rocks; 0 means none
var _rock_max := 0
var _close_every := 0  # ticks between closings; 0 means walls never close
var _close_rings := 0
var _ring := 1  # the next ring to close; ring 0 is the border, which is already wall
var _ticks := 0  # ticks played so far


## The seed makes the "random" food placement repeatable, so tests can predict it.
func _init(grid_size: Vector2i, seed_value := 1) -> void:
	_grid_size = grid_size
	board = Board.bordered(grid_size)
	dragon = Dragon.new(grid_size)
	_rng.seed = seed_value
	_rock_rng.seed = seed_value + 1
	place_food()


## A run on a level read from a text file: its map, its start, its goal, its rocks.
static func for_level(level: Level, seed_value := 1) -> Session:
	var session := Session.new(level.size, seed_value)
	session.board = level.make_board()
	session.dragon.body.assign(level.dragon_cells(session.dragon.body.size()))
	session.goal = level.goal
	session.pickups = level.pickups.duplicate()
	session._rock_every = level.rock_every
	session._rock_max = level.rock_max
	session.hunger_max = level.hunger
	session.hunger = level.hunger
	session._close_every = level.close_every
	session._close_rings = level.close_rings
	session.place_food()  # again, now that the map and the dragon are in place
	return session


## Start the run. Only the first call does anything.
func begin() -> void:
	if state == State.WAITING:
		state = State.PLAYING


## A player's arrow key: queue the turn, and the first one also starts the run.
## Once the run is over, keys do nothing.
func steer(direction: Vector2i) -> void:
	if state == State.DORMANT or state == State.CLEARED:
		return
	dragon.turn(direction)
	begin()


## One step of the rules. The run ends when the head enters a solid tile or the body.
## The cell the tail is leaving counts as free, unless the dragon is growing this tick
## (then the tail stays put, so entering it is a bite).
func tick() -> void:
	if state != State.PLAYING:
		return
	var before: Array[Vector2i] = dragon.body.duplicate()
	var old_tail: Vector2i = before.back()
	dragon.tick()
	var head: Vector2i = dragon.body[0]
	# Dragon.tick has already dropped the tail, so the body checked here is the new one.
	var bit_body: bool = dragon.body.slice(1).has(head)
	var bit_staying_tail := _pending_growth > 0 and head == old_tail
	var hit_solid := board.is_solid(head)
	if hit_solid and _powerup_clears(head):
		_burn(head)  # the held power clears the way, so there is no crash
		hit_solid = false
	if hit_solid or bit_body or bit_staying_tail:
		dragon.body.assign(before)  # the dragon stops on its last safe cell
		state = State.DORMANT
		return
	if head in pickups:
		powerup = PowerupKinds.make(pickups[head])
		pickups.erase(head)
	if hunger_max > 0:
		hunger -= 1
	if head == food:
		score += 1
		if powerup != null and powerup.prevents_growth():
			_spend_powerup()
		else:
			_pending_growth += GROWTH_PER_FOOD
		food = NO_FOOD
		hunger = hunger_max  # a glowberry refills the tank, even on the last tick of it
		if goal > 0 and score >= goal:
			state = State.CLEARED
			return
	if hunger_max > 0 and hunger <= 0:
		if powerup != null and powerup.rescues_hunger():
			hunger = hunger_max
			_spend_powerup()
		else:
			starved = true
			state = State.DORMANT
			return
	if _pending_growth > 0:
		# Growing means the tail stays where it was this step instead of following.
		dragon.body.append(old_tail)
		_pending_growth -= 1
	if food == NO_FOOD:
		place_food()
	_ticks += 1
	if _rock_every > 0 and _ticks % _rock_every == 0:
		_drop_rock()
	if _close_every > 0 and _ticks % _close_every == 0:
		_close_ring()


## Put the food on a random free cell: not solid, not under the dragon.
## Public so tests can call it directly. If the board is full there is no free cell.
func place_food() -> void:
	var free: Array[Vector2i] = []
	for y in _grid_size.y:
		for x in _grid_size.x:
			var cell := Vector2i(x, y)
			var taken: bool = board.is_solid(cell) or dragon.body.has(cell) or cell in pickups
			if not taken:
				free.append(cell)
	food = NO_FOOD if free.is_empty() else free[_rng.randi_range(0, free.size() - 1)]


## Let a rock fall on a random open cell: not on the dragon, not on the food, and not
## close to the head, so a rock can surprise the player but never ambush them.
## It becomes a solid tile, so the usual crash rule covers it. Capped at _rock_max.
func _drop_rock() -> void:
	if rocks.size() >= _rock_max:
		return
	var head := dragon.body[0]
	var open: Array[Vector2i] = []
	for cell in board.tiles:
		var distance: int = absi(cell.x - head.x) + absi(cell.y - head.y)
		var taken: bool = board.is_solid(cell) or dragon.body.has(cell) or cell == food
		taken = taken or cell in pickups
		if not taken and distance >= ROCK_SAFE_DISTANCE:
			open.append(cell)
	if open.is_empty():
		return
	var spot := open[_rock_rng.randi_range(0, open.size() - 1)]
	rocks.append(spot)
	board.tiles[spot] = "rock"


## Turn the next ring of floor into wall, working in from the border. A cell under the
## dragon, or close to its head, is skipped and tried again at the next closing, and the
## ring is only finished once every cell in it has closed. Food on a closed cell moves.
func _close_ring() -> void:
	if _ring > _close_rings:
		return
	var head := dragon.body[0]
	var skipped := 0
	for cell in board.tiles.keys():
		if _ring_of(cell) != _ring or board.is_solid(cell):
			continue
		var distance: int = absi(cell.x - head.x) + absi(cell.y - head.y)
		if dragon.body.has(cell) or distance < CLOSE_SAFE_DISTANCE:
			skipped += 1
		else:
			board.tiles[cell] = "wall"
			closed.append(cell)
			pickups.erase(cell)
	if skipped == 0:
		_ring += 1
	if food != NO_FOOD and board.is_solid(food):
		place_food()


## How many steps in from the border a cell is: 0 on the border, 1 just inside it, ...
func _ring_of(cell: Vector2i) -> int:
	var from_left_top := mini(cell.x, cell.y)
	var from_right_bottom := mini(_grid_size.x - 1 - cell.x, _grid_size.y - 1 - cell.y)
	return mini(from_left_top, from_right_bottom)


## Does the power the dragon holds clear whatever is on this cell out of its way?
func _powerup_clears(cell: Vector2i) -> bool:
	return powerup != null and powerup.clears(board.kind_at(cell))


## Clear a cell for the dragon and spend one charge of the power that did it.
func _burn(cell: Vector2i) -> void:
	rocks.erase(cell)
	board.tiles[cell] = "floor"
	_spend_powerup()


func _spend_powerup() -> void:
	powerup.charges -= 1
	if powerup.charges <= 0:
		powerup = null
