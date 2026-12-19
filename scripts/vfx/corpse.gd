class_name Corpse
extends RefCounted
## Cómo queda el cuerpo de un enemigo al morir: caído y bien apoyado en el suelo.
##
## - Los de suelo se desploman de espaldas nada más morir ([method topple]),
##   con su fotograma de «tocado» si su animación de muerte lo trae.
## - Los que vuelan caen girando por su cuenta (FlyingAnimationComponent); al
##   posarse se quedan con su fotograma de carcasa ([method settle]).
##
## En los dos casos el dibujo se asienta: su píxel más bajo queda justo sobre
## la base de la colisión del cuerpo, que es lo que toca el suelo. No hace falta
## arte nuevo: la pose sale de los fotogramas que ya tiene cada enemigo.

## Fotogramas a partir de los que una animación de muerte se toma por una caída
## que acaba en cuerpo (vale su último fotograma), y no por un estallido (vale
## el primero, el de «tocado»).
const CORPSE_MIN_FRAMES := 9
const TOPPLE_TIME := 0.38
## Segundos de espera, como mucho, a que un cuerpo que cae toque el suelo.
const SETTLE_WAIT := 6.0
## Inclinación con la que queda posado un volador, y segundos que tarda en
## rodar media vuelta hasta ella.
const REST_TILT := 0.3
const ROLL_TIME := 0.5
const ALPHA_MIN := 0.5


## Sprite principal del cuerpo [param body].
static func sprite_of(body: Node) -> AnimatedSprite2D:
	for child in body.get_children():
		if child is AnimatedSprite2D:
			return child
	return null


## ¿Es un enemigo que vuela (y por tanto cae girando él solo al morir)?
static func is_flyer(body: Node) -> bool:
	for child in body.get_children():
		if child is FlyingAnimationComponent:
			return true
	return false


## Desploma de espaldas a un enemigo de suelo que acaba de morir.
static func topple(body: Node2D) -> void:
	var sprite := sprite_of(body)
	if sprite == null:
		return
	# Nada más mueve ya el sprite: ni el equilibrio de la rueda ni las animaciones
	for child in body.get_children():
		if child is WheelBalance:
			child.set_physics_process(false)
	_pose(sprite)
	var foot := _foot(body)
	var from := sprite.rotation
	# De espaldas: mirando a la derecha cae hacia la izquierda, y al revés
	var to := PI * 0.5 if sprite.flip_h else -PI * 0.5
	var seat := func(angle: float) -> void:
		if is_instance_valid(sprite):
			sprite.rotation = angle
			_seat(sprite, foot)
	var tween := sprite.create_tween()
	tween.tween_method(seat, from, to, TOPPLE_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# Un rebote corto al dar contra el suelo
	tween.tween_method(seat, to, to * 0.9, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(seat, to * 0.9, to, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		if is_instance_valid(body) and body.is_inside_tree():
			ParticleFX.burst(body, ParticleFX.Kind.DUST, body.to_global(Vector2(0.0, foot))))


## Deja en su pose de carcasa a un enemigo volador cuando ya se ha posado.
static func settle(body: Node2D) -> void:
	var sprite := sprite_of(body)
	if sprite == null:
		return
	var physics := body as CharacterBody2D
	var waited := 0.0
	while physics and not physics.is_on_floor() and waited < SETTLE_WAIT:
		await body.get_tree().physics_frame
		if not is_instance_valid(body) or not body.is_inside_tree():
			return
		waited += body.get_physics_process_delta_time()
	if not is_instance_valid(sprite):
		return
	_pose(sprite)
	# Cae girando y se posa en cualquier ángulo: rueda lo que le falte hasta
	# quedar panza abajo, un poco ladeado hacia donde venía rodando
	var foot := _foot(body)
	var from := sprite.rotation
	# Volteado en vertical (apuntaba hacia atrás al morir), «panza abajo» es media vuelta
	var upright := PI if sprite.flip_v else 0.0
	var lean := REST_TILT if sin(from - upright) >= 0.0 else -REST_TILT
	var to := from + angle_difference(from, upright + lean)
	var seat := func(angle: float) -> void:
		if is_instance_valid(sprite):
			sprite.rotation = angle
			_seat(sprite, foot)
	seat.call(from)
	var tween := sprite.create_tween()
	tween.tween_method(seat, from, to, clampf(absf(to - from) / PI, 0.25, 1.0) * ROLL_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Fotograma de cuerpo caído: el final de la animación de muerte si acaba en
## carcasa, su primer fotograma («tocado») si es un estallido, o el de reposo.
static func _pose(sprite: AnimatedSprite2D) -> void:
	var frames := sprite.sprite_frames
	if frames == null:
		sprite.pause()
		return
	if frames.has_animation(&"death") and frames.get_frame_count(&"death") > 0:
		var count := frames.get_frame_count(&"death")
		sprite.animation = &"death"
		sprite.stop()
		sprite.frame = count - 1 if count >= CORPSE_MIN_FRAMES and not frames.get_animation_loop(&"death") else 0
	elif frames.has_animation(&"idle"):
		sprite.animation = &"idle"
		sprite.stop()
		sprite.frame = 0
	else:
		sprite.pause()


## Altura (en el espacio del cuerpo) de lo que toca el suelo: la base de su colisión.
static func _foot(body: Node2D) -> float:
	var foot := 0.0
	for child in body.get_children():
		var collider := child as CollisionShape2D
		if collider and collider.shape:
			var rect := collider.shape.get_rect()
			foot = maxf(foot, collider.position.y + (rect.position.y + rect.size.y) * absf(collider.scale.y))
	return foot


## Sube o baja el sprite para que su píxel más bajo quede a la altura [param foot].
static func _seat(sprite: AnimatedSprite2D, foot: float) -> void:
	sprite.position.y += foot - _lowest(sprite)


## Altura (en el espacio del cuerpo) del píxel opaco más bajo del fotograma
## actual, con la escala, el volteo y el giro que tenga el sprite.
static func _lowest(sprite: AnimatedSprite2D) -> float:
	var texture := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	var image := texture.get_image() if texture else null
	if image == null:
		return sprite.position.y
	if image.is_compressed():
		image.decompress()
	var used := image.get_used_rect()
	var size := Vector2(image.get_size())
	var origin := sprite.offset - (size * 0.5 if sprite.centered else Vector2.ZERO)
	var lowest := -INF
	for y in range(used.position.y, used.end.y):
		for x in range(used.position.x, used.end.x):
			if image.get_pixel(x, y).a < ALPHA_MIN:
				continue
			# Las cuatro esquinas del píxel: girado, la más baja no es siempre la misma
			for corner: Vector2 in [Vector2(x, y), Vector2(x + 1, y), Vector2(x, y + 1), Vector2(x + 1, y + 1)]:
				var point := origin + corner
				if sprite.flip_h:
					point.x = -point.x
				if sprite.flip_v:
					point.y = -point.y
				lowest = maxf(lowest, (sprite.transform * point).y)
	return lowest if lowest > -INF else sprite.position.y
