extends Node2D

# ─── Scene References ────────────────────────────────────────────────────────
@onready var hud: CanvasLayer         = $Hud
@onready var game_over_screen: CanvasLayer = $GameOver
@onready var move_timer: Timer        = $MoveTimer
@onready var food_sprite: Sprite2D    = $Food

@export var segment_scene: PackedScene

# ─── Grid Configuration ──────────────────────────────────────────────────────
const GRID_CELLS: int  = 20
const CELL_SIZE:  int  = 50
## Offset so the grid starts one cell below the top of the screen (room for HUD)
const GRID_OFFSET: Vector2 = Vector2(0, CELL_SIZE)

# ─── Direction Constants ──────────────────────────────────────────────────────
const DIR_UP:    Vector2 = Vector2( 0, -1)
const DIR_DOWN:  Vector2 = Vector2( 0,  1)
const DIR_LEFT:  Vector2 = Vector2(-1,  0)
const DIR_RIGHT: Vector2 = Vector2( 1,  0)

# ─── Snake State ──────────────────────────────────────────────────────────────
## Grid positions of each snake segment (index 0 = head)
var snake_positions: Array[Vector2] = []
## The actual Sprite2D nodes that render each segment
var snake_nodes: Array[Panel] = []

var move_dir:  Vector2 = DIR_UP
## Prevents the player from queuing multiple direction changes per tick
var can_move:  bool    = true

# ─── Game State ───────────────────────────────────────────────────────────────
const START_POS: Vector2 = Vector2(9, 9)
var score:         int   = 0
var game_started:  bool  = false
var food_pos:      Vector2


# ─────────────────────────────────────────────────────────────────────────────
#  Lifecycle
# ─────────────────────────────────────────────────────────────────────────────

func _ready() -> void:
	new_game()


func _process(_delta: float) -> void:
	handle_input()


# ─────────────────────────────────────────────────────────────────────────────
#  Game Flow
# ─────────────────────────────────────────────────────────────────────────────

func new_game() -> void:
	get_tree().paused = false
	get_tree().call_group("segments", "queue_free")

	score        = 0
	game_started = false
	move_dir     = DIR_UP
	can_move     = true

	game_over_screen.hide()
	update_score_label()
	spawn_snake()
	respawn_food()


func start_game() -> void:
	game_started = true
	move_timer.start()


func end_game() -> void:
	game_over_screen.show()
	move_timer.stop()
	game_started = false
	get_tree().paused = true


# ─────────────────────────────────────────────────────────────────────────────
#  Input
# ─────────────────────────────────────────────────────────────────────────────

## Reads directional input once per frame. `can_move` is reset to true by the
## timer so only one direction change is accepted per snake step.
func handle_input() -> void:

	var desired_dir := move_dir

	if   Input.is_action_just_pressed("move_forward")   and move_dir != DIR_DOWN:
		desired_dir = DIR_UP
	elif Input.is_action_just_pressed("move_backwards")  and move_dir != DIR_UP:
		desired_dir = DIR_DOWN
	elif Input.is_action_just_pressed("move_left")       and move_dir != DIR_RIGHT:
		desired_dir = DIR_LEFT
	elif Input.is_action_just_pressed("move_right")      and move_dir != DIR_LEFT:
		desired_dir = DIR_RIGHT

	# No direction change detected — nothing to do
	if desired_dir == move_dir:
		return

	# Start the game on the very first input
	if not game_started:
		start_game()

	# Only commit the direction change if we haven't already changed this tick
	if can_move:
		move_dir = desired_dir
		can_move = false


# ─────────────────────────────────────────────────────────────────────────────
#  Snake
# ─────────────────────────────────────────────────────────────────────────────

func spawn_snake() -> void:
	snake_positions.clear()
	snake_nodes.clear()

	# Build a 3-segment snake pointing upward from the start position
	for i in range(3):
		add_segment(START_POS + Vector2(0, i))


func add_segment(grid_pos: Vector2) -> void:
	snake_positions.append(grid_pos)

	var segment  = segment_scene.instantiate()
	segment.position = grid_to_world(grid_pos)
	add_child(segment)
	snake_nodes.append(segment)


## Advance the snake by one cell in `move_dir`, shift all segments forward,
## then run the three collision / pickup checks.
func step_snake() -> void:
	can_move = true

	# Save current positions so the tail segment knows where to move
	var previous_positions: Array[Vector2] = snake_positions.duplicate()

	# Move the head
	snake_positions[0] += move_dir

	# Each body segment follows the segment ahead of it
	for i in range(1, snake_positions.size()):
		snake_positions[i] = previous_positions[i - 1]

	# Sync sprite positions
	for i in range(snake_nodes.size()):
		snake_nodes[i].position = grid_to_world(snake_positions[i])

	check_wall_collision()
	check_self_collision()
	check_food_pickup(previous_positions)


# ─────────────────────────────────────────────────────────────────────────────
#  Collision & Pickup Checks
# ─────────────────────────────────────────────────────────────────────────────

func check_wall_collision() -> void:
	var head := snake_positions[0]
	var out_of_bounds := (
		head.x < 0 or head.x >= GRID_CELLS or
		head.y < 0 or head.y >= GRID_CELLS
	)
	if out_of_bounds:
		end_game()


func check_self_collision() -> void:
	var head := snake_positions[0]
	for i in range(1, snake_positions.size()):
		if head == snake_positions[i]:
			end_game()
			return


## `previous_positions` is passed in so the new tail segment is placed at the
## old tail position (where the last segment was before the step).
func check_food_pickup(previous_positions: Array[Vector2]) -> void:
	if snake_positions[0] != food_pos:
		return

	score += 1
	update_score_label()
	add_segment(previous_positions[-1])
	respawn_food()


# ─────────────────────────────────────────────────────────────────────────────
#  Food
# ─────────────────────────────────────────────────────────────────────────────

## Picks a random grid cell that is not occupied by the snake.
func respawn_food() -> void:
	var candidate: Vector2

	while true:
		candidate = Vector2(
			randi_range(0, GRID_CELLS - 1),
			randi_range(0, GRID_CELLS - 1)
		)
		if candidate not in snake_positions:
			break

	food_pos = candidate
	food_sprite.position = grid_to_world(food_pos)


# ─────────────────────────────────────────────────────────────────────────────
#  Helpers
# ─────────────────────────────────────────────────────────────────────────────

func grid_to_world(grid_pos: Vector2) -> Vector2:
	return grid_pos * CELL_SIZE + GRID_OFFSET


func update_score_label() -> void:
	hud.get_node("MarginContainer/Label").text = "SCORE: %d" % score


# ─────────────────────────────────────────────────────────────────────────────
#  Signal Callbacks
# ─────────────────────────────────────────────────────────────────────────────

func _on_move_timer_timeout() -> void:
	step_snake()


func _on_game_over_restart() -> void:
	new_game()
