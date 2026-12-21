class_name ParticleFX
extends RefCounted
## Fábrica central de partículas del juego.
##
## Todo se genera por código con CPUParticles2D sin textura (cuadrados de 1 px
## escalados), así encaja con el pixel art y no depende de assets externos.
##
## - [method burst]: efecto puntual que se libera solo al terminar.
## - [method emitter]: emisor continuo que el llamador añade donde quiera.
## - [method configure]: aplica un preset a un CPUParticles2D ya existente.

enum Kind {
	# --- Ráfagas (one-shot) ---
	HIT,        ## Chispas al recibir daño
	EXPLOSION,  ## Muerte de un robot
	SMOKE,      ## Humo que acompaña a la explosión
	MUZZLE,     ## Fogonazo al disparar
	IMPACT,     ## Proyectil o rayo chocando contra algo
	SLASH,      ## Golpe cuerpo a cuerpo
	ELECTRIC,   ## Descarga eléctrica en área
	DASH,       ## Arranque del dash de posesión
	POSSESS,    ## Implosión al entrar en un huésped
	EJECT,      ## Estallido al salir de un huésped / teletransporte
	DUST,       ## Polvo de salto y aterrizaje
	# --- Emisores continuos ---
	TRAIL,      ## Estela que sigue a un cuerpo
	SPARKS,     ## Chisporroteo de peligros del entorno
	MOTES,      ## Motas flotantes de ambiente
	PORTAL,     ## Remolino de un portal
	BEAM,       ## Chisporroteo a lo largo de un rayo láser (el llamador ajusta emission_rect_extents)
	AURA,       ## Motas que suben alrededor de un cuerpo poseído
}

const PLAYER_COLOR := Color(0.45, 0.95, 1.0)
const ENEMY_COLOR := Color(1.0, 0.55, 0.2)
const NEUTRAL_COLOR := Color(1.0, 0.95, 0.75)
const SMOKE_COLOR := Color(0.55, 0.55, 0.6, 0.7)
const DUST_COLOR := Color(0.8, 0.8, 0.85, 0.6)

## Por encima de personajes y tiles, por debajo de una futura capa de UI.
const Z_INDEX := 20

## Material compartido sin iluminación: las partículas brillan aunque el nivel esté a oscuras.
static var _unshaded: CanvasItemMaterial


## Color asociado al bando: cian para el jugador, naranja para los enemigos.
static func team_color(team: TeamComponent) -> Color:
	if not is_instance_valid(team):
		return NEUTRAL_COLOR
	return PLAYER_COLOR if team.team == TeamComponent.Team.PLAYER else ENEMY_COLOR


## Lanza una ráfaga en [param pos] (coordenadas globales) y la libera al acabar.
## Nodo del que cuelgan los efectos sueltos (partículas, luces, líneas) del mundo
## de [param context]. Normalmente es la escena; si el contexto vive en un
## lienzo propio (el menú dibuja su «nivel» en un SubViewport), es ese lienzo:
## colgados de la escena saldrían en otro sistema de coordenadas.
static func world_host(context: Node) -> Node:
	var tree := context.get_tree()
	var viewport := context.get_viewport()
	if viewport != null and viewport != tree.root:
		return viewport
	return tree.current_scene if tree.current_scene else tree.root


## [param context] es cualquier nodo dentro del árbol; solo se usa para localizar la escena.
static func burst(
		context: Node,
		kind: Kind,
		pos: Vector2,
		dir: Vector2 = Vector2.ZERO,
		tint: Color = NEUTRAL_COLOR) -> CPUParticles2D:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return null

	var host := world_host(context)

	var particles := CPUParticles2D.new()
	configure(particles, kind, dir, tint)
	particles.one_shot = true
	particles.emitting = false
	if context.get_tree().paused:
		# Con el juego en pausa solo pide ráfagas quien sigue vivo (la terminal
		# de inicio mientras el nivel espera la primera acción). Si la ráfaga se
		# quedara congelada con el resto del mundo, se irían amontonando y
		# saltarían todas a la vez al reanudar.
		particles.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(particles)
	particles.global_position = pos
	particles.finished.connect(particles.queue_free)
	particles.emitting = true
	if kind == Kind.MUZZLE:
		GlowLight.flash(context, pos, tint, 60.0, 0.12)
	return particles


## Crea un emisor continuo ya configurado. El llamador decide dónde colgarlo.
static func emitter(kind: Kind, tint: Color = NEUTRAL_COLOR) -> CPUParticles2D:
	var particles := CPUParticles2D.new()
	configure(particles, kind, Vector2.ZERO, tint)
	particles.one_shot = false
	particles.emitting = true
	return particles


## Deja de emitir y libera el emisor cuando mueren sus últimas partículas.
static func fade_out(particles: CPUParticles2D) -> void:
	if not is_instance_valid(particles):
		return
	particles.emitting = false
	if not particles.is_inside_tree():
		particles.queue_free()
		return
	particles.get_tree().create_timer(particles.lifetime).timeout.connect(particles.queue_free)


## Aplica el preset [param kind] a [param p]. [param dir] orienta los efectos direccionales.
static func configure(p: CPUParticles2D, kind: Kind, dir: Vector2 = Vector2.ZERO, tint: Color = NEUTRAL_COLOR) -> void:
	var aim := dir.normalized() if dir != Vector2.ZERO else Vector2.UP

	# Valores base comunes; cada preset solo cambia lo que necesita.
	if _unshaded == null:
		_unshaded = CanvasItemMaterial.new()
		_unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	p.material = _unshaded
	p.z_index = Z_INDEX
	p.local_coords = false
	p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_POINT
	p.explosiveness = 1.0
	p.randomness = 0.0
	p.direction = aim
	p.gravity = Vector2.ZERO
	p.color = Color.WHITE
	p.color_ramp = _fade(tint)

	match kind:
		Kind.HIT:
			p.amount = 10
			p.lifetime = 0.35
			p.spread = 55.0
			p.gravity = Vector2(0.0, 300.0)
			_speed(p, 60.0, 140.0)
			_size(p, 1.0, 2.0)
			p.color_ramp = _fade(Color.WHITE, tint)
		Kind.EXPLOSION:
			p.amount = 36
			p.lifetime = 0.7
			p.spread = 180.0
			p.gravity = Vector2(0.0, 220.0)
			p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 6.0
			_speed(p, 40.0, 190.0)
			_size(p, 1.5, 3.5)
			_damping(p, 60.0, 120.0)
			p.color_ramp = _fade(Color.WHITE, tint)
		Kind.SMOKE:
			p.amount = 12
			p.lifetime = 0.9
			p.direction = Vector2.UP
			p.spread = 60.0
			p.gravity = Vector2(0.0, -30.0)
			p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 8.0
			_speed(p, 10.0, 35.0)
			_size(p, 3.0, 6.0)
			p.color_ramp = _fade(SMOKE_COLOR)
		Kind.MUZZLE:
			p.amount = 8
			p.lifetime = 0.18
			p.spread = 22.0
			_speed(p, 90.0, 200.0)
			_size(p, 1.0, 2.0)
			_damping(p, 200.0, 400.0)
			p.color_ramp = _fade(Color.WHITE, tint)
		Kind.IMPACT:
			p.amount = 9
			p.lifetime = 0.3
			p.direction = -aim # Rebota en sentido contrario al proyectil
			p.spread = 70.0
			p.gravity = Vector2(0.0, 250.0)
			_speed(p, 50.0, 130.0)
			_size(p, 1.0, 2.0)
		Kind.SLASH:
			p.amount = 8
			p.lifetime = 0.2
			p.spread = 35.0
			_speed(p, 80.0, 160.0)
			_size(p, 1.0, 2.5)
			_damping(p, 150.0, 300.0)
		Kind.ELECTRIC:
			p.amount = 22
			p.lifetime = 0.4
			p.spread = 180.0
			p.explosiveness = 0.6
			p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 18.0
			_speed(p, 10.0, 60.0)
			_size(p, 1.0, 2.0)
			p.color_ramp = _fade(Color.WHITE, tint)
		Kind.DASH:
			p.amount = 16
			p.lifetime = 0.35
			p.direction = -aim # Sale despedido hacia atrás
			p.spread = 40.0
			_speed(p, 40.0, 150.0)
			_size(p, 1.0, 2.5)
			_damping(p, 100.0, 200.0)
		Kind.POSSESS:
			p.amount = 28
			p.lifetime = 0.45
			p.spread = 180.0
			p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
			p.emission_sphere_radius = 26.0
			p.radial_accel_min = -260.0 # Aceleración negativa: implosiona hacia el huésped
			p.radial_accel_max = -180.0
			_speed(p, 0.0, 5.0)
			_size(p, 1.0, 2.5)
			p.color_ramp = _fade(tint, Color.WHITE)
		Kind.EJECT:
			p.amount = 22
			p.lifetime = 0.4
			p.spread = 180.0
			_speed(p, 70.0, 170.0)
			_size(p, 1.0, 2.5)
			_damping(p, 150.0, 300.0)
			p.color_ramp = _fade(Color.WHITE, tint)
		Kind.DUST:
			p.amount = 7
			p.lifetime = 0.4
			p.direction = Vector2.UP
			p.spread = 75.0
			p.gravity = Vector2(0.0, -20.0)
			_speed(p, 15.0, 45.0)
			_size(p, 1.5, 3.0)
			p.color_ramp = _fade(DUST_COLOR)
		Kind.TRAIL:
			p.amount = 24
			p.lifetime = 0.35
			p.explosiveness = 0.0
			p.spread = 180.0
			p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 4.0
			_speed(p, 0.0, 12.0)
			_size(p, 1.5, 3.0)
		Kind.SPARKS:
			p.amount = 10
			p.lifetime = 0.5
			p.explosiveness = 0.3
			p.randomness = 0.8
			p.spread = 60.0
			p.gravity = Vector2(0.0, 260.0)
			_speed(p, 30.0, 90.0)
			_size(p, 1.0, 2.0)
			p.color_ramp = _fade(Color.WHITE, tint)
		Kind.MOTES:
			p.amount = 50
			p.lifetime = 6.0
			p.preprocess = 6.0 # Ya hay motas en pantalla al cargar el nivel
			p.explosiveness = 0.0
			p.randomness = 1.0
			p.direction = Vector2.UP
			p.spread = 30.0
			p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
			p.emission_rect_extents = Vector2(300.0, 170.0)
			_speed(p, 3.0, 10.0)
			_size(p, 1.0, 2.0)
			p.color_ramp = _pulse(tint)
		Kind.AURA:
			p.amount = 22
			p.lifetime = 0.7
			p.explosiveness = 0.0
			p.randomness = 1.0
			p.direction = Vector2.UP
			p.spread = 25.0
			p.gravity = Vector2(0.0, -40.0)
			p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 9.0
			_speed(p, 8.0, 26.0)
			_size(p, 1.0, 2.0)
			p.color_ramp = _fade(Color.WHITE, tint)
		Kind.BEAM:
			p.amount = 14
			p.lifetime = 0.45
			p.explosiveness = 0.0
			p.randomness = 1.0
			p.spread = 180.0
			p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
			p.emission_rect_extents = Vector2(2.0, 8.0)
			_speed(p, 4.0, 16.0)
			_size(p, 1.0, 2.0)
			p.color_ramp = _fade(Color.WHITE, tint)
		Kind.PORTAL:
			p.amount = 18
			p.lifetime = 0.9
			p.explosiveness = 0.0
			p.spread = 180.0
			p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
			p.emission_sphere_radius = 14.0
			p.radial_accel_min = -40.0
			p.radial_accel_max = -20.0
			p.tangential_accel_min = 30.0
			p.tangential_accel_max = 60.0
			_speed(p, 0.0, 4.0)
			_size(p, 1.0, 2.0)
			p.color_ramp = _fade(tint, Color.WHITE)


static func _speed(p: CPUParticles2D, low: float, high: float) -> void:
	p.initial_velocity_min = low
	p.initial_velocity_max = high


static func _size(p: CPUParticles2D, low: float, high: float) -> void:
	p.scale_amount_min = low
	p.scale_amount_max = high


static func _damping(p: CPUParticles2D, low: float, high: float) -> void:
	p.damping_min = low
	p.damping_max = high


## Degradado de [param from] a [param to] que termina transparente.
static func _fade(from: Color, to: Color = from) -> Gradient:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	gradient.colors = PackedColorArray([from, to, Color(to.r, to.g, to.b, 0.0)])
	return gradient


## Degradado que aparece y desaparece suavemente (para partículas de vida larga).
static func _pulse(tint: Color) -> Gradient:
	var clear := Color(tint.r, tint.g, tint.b, 0.0)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	gradient.colors = PackedColorArray([clear, tint, tint, clear])
	return gradient
