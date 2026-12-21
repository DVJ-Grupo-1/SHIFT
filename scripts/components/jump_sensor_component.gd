class_name JumpSensorComponent
extends Node2D

@onready var wall_ray: RayCast2D = $WallRay
@onready var landing_ray: RayCast2D = $LandingRay

var in_jump_zone: bool = false

func set_facing_direction(dir_x: float) -> void:
	if dir_x != 0:
		scale.x = sign(dir_x)

## ¿Tiene delante un escalón al que se sube de un salto? Hace falta pared delante
## y, más allá, un sitio donde caer por encima de ella.
func can_jump_wall() -> bool:
	if not (wall_ray.is_colliding() and landing_ray.is_colliding()):
		return false
	# Un muro más alto que el salto: el rayo que busca dónde caer nace dentro de
	# él, no lo detecta y daría por bueno el suelo de más abajo. No es un escalón
	if _inside_solid(landing_ray.global_position):
		return false
	var hit_y := landing_ray.get_collision_point().y
	var origin_y := landing_ray.global_position.y
	return hit_y > origin_y + 4.0


func _inside_solid(point: Vector2) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = point
	query.collision_mask = landing_ray.collision_mask
	query.collide_with_areas = false
	return not get_world_2d().direct_space_state.intersect_point(query, 1).is_empty()


func can_jump_one_way(target_y: float) -> bool:
	var target_is_above = target_y < global_position.y - 24.0
	return in_jump_zone and target_is_above
