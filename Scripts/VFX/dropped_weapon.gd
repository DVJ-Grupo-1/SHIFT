class_name DroppedWeapon
extends Node2D
## Arma que se le cae a un enemigo al morir: sale despedida girando, rebota en
## el suelo y las paredes, se queda tirada un momento y se desvanece.
##
## Se usa con [method drop], que saca el sprite del arma de su dueño (para que no
## desaparezca con el cuerpo) y lo cuelga de la escena.

const GRAVITY := 620.0
const BOUNCE := 0.38
## Segundos que se queda en el suelo antes de desvanecerse.
const REST_TIME := 1.6
const FADE_TIME := 0.5
## Si no encuentra suelo (cae al vacío), desaparece a los pocos segundos.
const MAX_AIR_TIME := 4.0
const WORLD_MASK := 1

var velocity: Vector2 = Vector2.ZERO
var spin: float = 0.0
## Distancia del centro del arma al suelo cuando está tumbada.
var half_height: float = 2.0
var _resting: bool = false
var _air_time: float = 0.0


## Suelta [param sprite] donde está, con un empujón hacia [param push].
static func drop(sprite: Node2D, push: Vector2) -> DroppedWeapon:
	if not is_instance_valid(sprite) or not sprite.is_inside_tree():
		return null
	var scene := sprite.get_tree().current_scene
	if scene == null:
		return null
	var weapon := DroppedWeapon.new()
	weapon.name = "ArmaCaida"
	weapon.velocity = push
	weapon.spin = (9.0 + randf() * 5.0) * (1.0 if push.x >= 0.0 else -1.0)
	weapon.z_index = sprite.z_index
	scene.add_child(weapon)
	weapon.global_position = sprite.global_position
	weapon.rotation = sprite.global_rotation
	sprite.get_parent().remove_child(sprite)
	weapon.add_child(sprite)
	sprite.position = Vector2.ZERO
	sprite.rotation = 0.0
	weapon.reset_physics_interpolation()
	return weapon


func _physics_process(delta: float) -> void:
	if _resting:
		return
	_air_time += delta
	if _air_time > MAX_AIR_TIME:
		queue_free()
		return
	velocity.y += GRAVITY * delta
	var step := velocity * delta
	var space := get_world_2d().direct_space_state

	# Paredes: rebota de lado
	if absf(step.x) > 0.0:
		var side := PhysicsRayQueryParameters2D.create(global_position, global_position + Vector2(step.x + signf(step.x) * 3.0, 0.0), WORLD_MASK)
		if not space.intersect_ray(side).is_empty():
			velocity.x = -velocity.x * BOUNCE
			step.x = 0.0

	# Suelo: rebota perdiendo fuerza hasta quedarse tumbada
	if step.y > 0.0:
		var from := global_position + Vector2(step.x, 0.0)
		var down := PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, step.y + half_height), WORLD_MASK)
		var hit := space.intersect_ray(down)
		if not hit.is_empty():
			global_position = Vector2(from.x, hit.position.y - half_height)
			if velocity.y > 90.0:
				velocity = Vector2(velocity.x * 0.55, -velocity.y * BOUNCE)
				spin *= 0.5
				Sfx.play(self, Sfx.Id.IMPACT, global_position, 1.5, -10.0)
			else:
				_rest()
			return
	global_position += step
	rotation += spin * delta


func _rest() -> void:
	_resting = true
	velocity = Vector2.ZERO
	# Tumbada: el ángulo plano más cercano al que traía
	var flat := roundf(rotation / PI) * PI
	var tween := create_tween()
	tween.tween_property(self, "rotation", flat, 0.08)
	tween.tween_interval(REST_TIME)
	tween.tween_property(self, "modulate:a", 0.0, FADE_TIME)
	tween.tween_callback(queue_free)
