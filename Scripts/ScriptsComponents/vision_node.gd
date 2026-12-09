
extends Node2D
class_name VisionNode

@export_group("Vision")
@export_range(1.0, 2000.0, 1.0, "or_greater", "suffix:px") var vision_range := 350.0
@export_range(1.0, 180.0, 1.0, "suffix:deg") var vision_angle := 80.0
@export_range(0.1, 45.0, 0.1, "suffix:deg") var ray_step := 2.0
@export var facing_right := true

@export_group("Appearance")
@export var show_vision := true
@export var show_debug := true
@export var vision_color := Color(1.0, 0.1, 0.1, 0.25)

@export_group("State detection")
@export var state_machine: StateMachine
@export var target_group := "player"
@export var idle_state_name := "IdleState"
@export var follow_state_name := "FollowState"

# Collision Layer 3 = VisionOccluder
const OCCLUDER_MASK := 1 << 2

@export var robot_body: CollisionObject2D

@onready var vision_origin: Marker2D = $VisionOrigin
@onready var vision_polygon: Polygon2D = $VisionPolygon

var debug_rays: Array[Dictionary] = []


func _ready() -> void:
	vision_polygon.color = vision_color
	vision_polygon.visible = show_vision
	vision_polygon.z_index = 5


func _process(_delta: float) -> void:
	update_vision()
	_update_enemy_state()


func _update_enemy_state() -> void:
	if not state_machine or not state_machine.current_state:
		return

	var current_state_name := state_machine.current_state.name
	if current_state_name == "PossessedState":
		return

	var target := _get_target()
	var target_visible := target != null and can_see_target(target)

	if target_visible and current_state_name == idle_state_name:
		if state_machine.has_state(follow_state_name):
			state_machine.transition_to(follow_state_name, {
				"target": target,
				"target_pos": target.global_position
			})
	elif not target_visible and current_state_name == follow_state_name:
		if state_machine.has_state(idle_state_name):
			state_machine.transition_to(idle_state_name)


func _get_target() -> Node2D:
	for node in get_tree().get_nodes_in_group(target_group):
		if node is Node2D:
			return node
	return null


func calculate_visibility() -> PackedVector2Array:
	var points := PackedVector2Array()
	debug_rays.clear()

	var space := get_world_2d().direct_space_state
	var origin := vision_origin.global_position

	var forward := Vector2.RIGHT if facing_right else Vector2.LEFT
	var center_angle := forward.angle()
	var half_angle := deg_to_rad(vision_angle / 2.0)

	# Polygon origin
	points.append(vision_polygon.to_local(origin))

	var angle := -half_angle

	while angle <= half_angle + 0.001:
		var direction := Vector2.RIGHT.rotated(
			center_angle + angle
		)

		var endpoint := origin + direction * vision_range

		var query := PhysicsRayQueryParameters2D.create(
			origin,
			endpoint,
			OCCLUDER_MASK
		)

		if robot_body:
			query.exclude = [robot_body.get_rid()]

		var hit := space.intersect_ray(query)
		var blocked := not hit.is_empty()

		if blocked:
			endpoint = hit.position

		# Polygon uses its own local coordinates
		points.append(vision_polygon.to_local(endpoint))

		# Save information for debug drawing
		debug_rays.append({
			"endpoint": endpoint,
			"blocked": blocked
		})

		angle += deg_to_rad(ray_step)

	return points


func update_vision() -> void:
	if not is_instance_valid(vision_origin):
		return

	vision_polygon.visible = show_vision
	vision_polygon.polygon = calculate_visibility()

	queue_redraw()


func _draw() -> void:
	if not show_debug:
		return

	var origin := to_local(vision_origin.global_position)

	# Draw vision rays
	for ray in debug_rays:
		var endpoint: Vector2 = to_local(ray["endpoint"])
		var blocked: bool = ray["blocked"]

		var color := Color.RED if blocked else Color.LIME_GREEN

		draw_line(origin, endpoint, color, 1.0)

		if blocked:
			draw_circle(endpoint, 3.0, Color.YELLOW)

	# Vision origin
	draw_circle(origin, 4.0, Color.CYAN)


func can_see_target(target: Node2D) -> bool:
	if not is_instance_valid(target):
		return false

	var origin := vision_origin.global_position
	var target_position := target.global_position
	var direction := target_position - origin

	# 1. Distance check
	if direction.length() > vision_range:
		return false

	# 2. Directional vision check
	var forward := Vector2.RIGHT if facing_right else Vector2.LEFT

	var angle: float = abs(forward.angle_to(direction.normalized()))

	if angle > deg_to_rad(vision_angle / 2.0):
		return false

	# 3. Line of sight check
	var space := get_world_2d().direct_space_state

	var query := PhysicsRayQueryParameters2D.create(
		origin,
		target_position,
		OCCLUDER_MASK
	)

	if robot_body:
		query.exclude = [robot_body.get_rid()]

	var result := space.intersect_ray(query)

	return result.is_empty()
