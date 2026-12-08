class_name JumpSensorComponent
extends Node2D

@onready var wall_ray: RayCast2D = $WallRay
@onready var landing_ray: RayCast2D = $LandingRay

var in_jump_zone: bool = false

func set_facing_direction(dir_x: float) -> void:
	if dir_x != 0:
		scale.x = sign(dir_x)

func can_jump_wall() -> bool:
	if wall_ray.is_colliding() and landing_ray.is_colliding():
		var hit_y = landing_ray.get_collision_point().y
		var origin_y = landing_ray.global_position.y
		return hit_y > origin_y + 4.0
	return false

func can_jump_one_way(target_y: float) -> bool:
	var target_is_above = target_y < global_position.y - 24.0
	return in_jump_zone and target_is_above
