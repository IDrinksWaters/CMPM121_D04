# Design

## Target

A blue dragon that must eat glowberries to stay alive. Eating a lot of them
makes it evolve. Playing should feel hungry and greedy: every berry makes the
dragon longer, and its own body becomes the obstacle.

## Menu choices

| Item                  | Group    | Done when (in your words)                                                                                     |
| --------------------- | -------- | ------------------------------------------------------------------------------------------------------------- |
| Levels in text files  | Language | Three levels in `levels/`, one character per cell, with a legend mapping characters to tile kinds.            |
| Powerups (evolutions) | Systems  | Three evolutions, each a class with the same small interface. A fourth needs one new class and a registration |

## Words we use

| Word      | Meaning                                                  | In code                                                     |
| --------- | -------------------------------------------------------- | ----------------------------------------------------------- |
| cell      | one square of the grid                                   | `Vector2i`                                                  |
| session   | one run at the game; owns the board and the dragon       | `Session` in `core/session.gd`                              |
| tick      | one step of the rules; the dragon moves one cell         | `Session.tick()`, `Dragon.tick()`                           |
| tile kind | what a cell is made of, such as `floor` or `wall`        | `Board.TILES`, `TILES` in `tools/build_art.py`              |
| piece     | one model in the kit: head, straight, turn, tail         | `Kit.Piece`, `PIECES` in `tools/build_art.py`               |
| glowberry | fruits on the cell, grows dragon and increase its length | `Session.food` (to rename), `PROPS` in `tools/build_art.py` |
| score     | glowberries eaten this run                               | `Session.score`                                             |
| growth    | cells gained per glowberry (3)                           | `Session.GROWTH_PER_FOOD`                                   |
| seed      | fixed number that makes glowberry placement repeatable   | `Session._init(seed_value)`                                 |
| hunger    | ticks left before starving; a glowberry refills it       | `Session.hunger`                                            |
| evolution | a one-use power collected from the floor                    | `core/powerups/`                                            |
| level     | a board layout loaded from a text file                   | `levels/*.txt`, `core/level.gd`                             |
| legend    | a level's table mapping one character to one tile kind   | level file, parsed by `Level`                               |

## Levels and powerups

The three levels in `levels/` use a legend to map one character to a tile, the
dragon's start, or a pickup. Rockfall introduces falling boulders, The Coil uses
long walls to make tight turns, and Closing Hunger adds a countdown and walls
that close in.

| Level | Pickup | What one charge does |
| --- | --- | --- |
| Rockfall | Ember Breath, an orange flame | Clears the next boulder the dragon hits. |
| The Coil | Frost Coil, a blue ring | The next glowberry still counts toward the goal and restores energy, but adds no new growth. |
| Closing Hunger | Aurora Seed, a green seed | Refills energy when it runs out. A glowberry collected on that tick takes priority and saves the charge. |

The dragon holds one pickup at a time. A new one replaces the held power. The
Session calls the shared `Powerup` methods and spends charges. Each subclass
supplies its effect and display text. To place a new power, register its ID in
`PowerupKinds`, use the ID in a level legend, and export a pickup model with the
same name from `tools/build_art.py`.

## Where things live

- Rules and state: `core/` (`Session` board, dragon, glowberry, score, random
  number generator).
- Drawing and input: `app/main.gd`. It calls `session.tick()`, then reads the
  Session and redraws. It never decides a rule.
- Events go one way: key press → `session.dragon.turn()`; after each tick,
  `main.gd` reads the Session.
- Art: `tools/build_art.py` → `art/dragon_kit.glb` → `Stage.load_kit()` →
  `meshes["food"]`.

## Adding a tile kind

1. Write a builder in `tools/build_art.py` and add it to `TILES`.
2. Add the name to `Board.TILES` in `core/board.gd`.
3. Run `deno task art`.
4. Add a test for anything that may act diferently.

## Patterns, and what they bought us

- **Flyweight** (`meshes` in `app/main.gd`): one mesh shared by all segments, so
  a long dragon is cheap to draw.
- **Registry** (`PIECES`, `TILES`, `PROPS`): a new kind is one builder and one
  line.
- **Seeded random number generator** (`Session._rng`): tests can predict
  glowberry placement.
- **Core apart from the engine** (`Session` is a `RefCounted`): rules are
  testable without scenes.
- **Strategy** ( `core/powerups/`): each evolution has the same interface, so
  adding one doesn't change `Session`.

## One idea we carried over

**A core kept apart from the framework.**

- **The problem:** rules tangled with drawing can't be tested without runing the
  game.
- **The practice:** rules live in a plain module; a thin adapter handles input
  and drawing.
- **The mechanism:** `Session` extends `RefCounted`, the scene is a `Node3D`,
  and tests build `Session` directly.

## Sources we relied on

| Claim                                               | Source (link)                                                                   | How we checked it |
| --------------------------------------------------- | ------------------------------------------------------------------------------- | ----------------- |
| The pale cyan Ice Fin color survives the Blender export. | [Blender 5.2 glTF exporter - Base Color](https://docs.blender.org/manual/en/5.2/addons/scene_gltf2.html#base-color) | Rebuilt the GLB and compared its linear base color to the Blender material. In the Godot kit preview, the pale horns and fins stand out against the blue scales. |
| A set seed makes `RandomNumberGenerator` repeatable | https://docs.godotengine.org/en/stable/classes/class_randomnumbergenerator.
see html | _TODO_            |
| A `CanvasLayer` draws above the 3D world            | https://docs.godotengine.org/en/stable/classes/class_canvaslayer. 
see html           | _TODO_            |
| Press Start 2P Font                                 | https://github.com/google/fonts/tree/main/ofl/pressstart2p 
see html           | Use as font assets, we load it in FONT_PATH in main 
| jsfxr                                               | https://sfxr.me/
see html           | We use this website to create sound effect, and load them into the game, thats how we got our sound effects
