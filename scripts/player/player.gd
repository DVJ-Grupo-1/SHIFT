class_name Prota
extends CharacterBody2D

## Distancia máxima, en píxeles, que baja al empezar para apoyarse en el suelo.
const MAX_DROP := 2000.0

@export var health_comp: HealthComponent
@onready var animated_sprite: AnimatedSprite2D = get_node_or_null("AnimatedSprite2D2") as AnimatedSprite2D

## Centro de la bola respecto al cuerpo: apoyada en los pies.
const SWARM_OFFSET := Vector2(0.0, -10.0)

## Sin nivel alrededor (el menú principal): no monta HUD, flujo de nivel ni
## terminal de inicio, y no se recoloca. Hay que ponerlo antes de añadirlo al árbol.
var standalone: bool = false

## El cuerpo visible del virus: una bola de bits que rueda.
var swarm: VirusSwarm


func _ready() -> void:
	if not health_comp:
		health_comp = get_node_or_null("HealthComponent") as HealthComponent
	if health_comp and not health_comp.died.is_connected(_on_died):
		health_comp.died.connect(_on_died)
	# El virus se ve como un enjambre de bits; el sprite queda oculto (el HUD
	# sigue sacando de él la silueta del icono)
	if animated_sprite:
		animated_sprite.visible = false
	swarm = VirusSwarm.new()
	swarm.name = "Enjambre"
	swarm.body = self
	swarm.position = SWARM_OFFSET
	add_child(swarm)
	# La bola pierde bits con la vida
	if health_comp:
		health_comp.health_changed.connect(_on_health_changed)
	# Las plataformas atravesables necesitan más margen del que traen los tiles
	OneWayPlatforms.widen_margins(self)
	# Algún tile de cinta transportadora no trae colisión: se tapan los huecos
	Conveyor.fill_gaps(self)
	Conveyor.animate(self)
	if standalone:
		return
	# Las trampas de tiles (pinchos, láseres) necesitan un gestor por nivel
	TileHazards.ensure.call_deferred(self)
	# Interfaz de partida (vida, objetivo, pausa...)
	GameHUD.ensure.call_deferred(self)
	# Si la zona tiene partida guardada (punto de guardado), se retoma desde ahí
	ZoneState.restore.call_deferred(self)
	# Arranque en quieto y pantallas de derrota y victoria
	LevelFlow.ensure.call_deferred(self)
	# Empieza siempre con los pies en el suelo, esté donde esté colocado en la escena
	_drop_to_floor.call_deferred()


## Baja al jugador hasta el suelo que tenga debajo. Hace falta porque el nivel
## arranca congelado: si no, se quedaría flotando hasta la primera acción.
## Paso de la caída inicial hasta el suelo, en píxeles.
const DROP_STEP := 8.0

func _drop_to_floor() -> void:
	# Un frame de física: las colisiones del nivel ya están registradas y cualquier
	# recolocación (punto de guardado, vuelta al lobby) ya se ha aplicado
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var start := global_position
	# A pasos cortos: de un solo tirón largo atravesaba las plataformas
	# atravesables y acababa en el suelo de debajo (o encima de un enemigo)
	var landed := false
	var fallen := 0.0
	while fallen < MAX_DROP and not landed:
		landed = move_and_collide(Vector2.DOWN * DROP_STEP) != null
		fallen += DROP_STEP
	if not landed:
		# No hay suelo debajo: se queda donde lo pusieron
		global_position = start
		if not LevelTerminal.claim(self):
			SpawnTerminal.ensure(self)
		return
	# Un movimiento tan largo solo se resuelve con unos píxeles de precisión:
	# se remata con pasos cortos hasta quedar apoyado
	for step: float in [16.0, 2.0, 0.25]:
		move_and_collide(Vector2.DOWN * step)
	velocity = Vector2.ZERO
	reset_physics_interpolation()
	# Ya en su sitio: empieza escondido en una terminal de pared hasta la primera
	# acción, salvo que vuelva de un nivel (entonces aparece dentro de su terminal)
	if not LevelTerminal.claim(self):
		SpawnTerminal.ensure(self)


## Cambia la forma del virus. Los nombres son los de las animaciones del sprite
## original; andar, saltar y aterrizar los resuelve solo el enjambre.
func play_animation(animation: StringName, _facing: float = 0.0) -> void:
	if swarm == null:
		return
	match animation:
		&"DashColision":
			swarm.burst(220.0)
		&"SaltoAbajo":
			swarm.burst(120.0)
		&"Muerte":
			swarm.die()
		_:
			swarm.release()


## Afila el enjambre en flecha hacia [param direction]: en el salto de posesión
## sigue la trayectoria. [method level_sprite] lo devuelve a bola.
func aim_sprite(direction: Vector2) -> void:
	if swarm:
		swarm.aim(direction)


func level_sprite() -> void:
	if swarm:
		swarm.release()


## Punto del que sale el salto de posesión y su línea de apuntado: el ojo.
func aim_origin() -> Vector2:
	return swarm.eye_global() if swarm else global_position


## Sale de [param from] (posición global) bit a bit y se agrupa.
func emerge_from(from: Vector2) -> void:
	if swarm:
		swarm.gather_from(from)


## Rueda del ratón (pulsada): el virus suelta una de sus frases, remezclada.
## También poseyendo un robot; muerto, no.
func _unhandled_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_MIDDLE:
		return
	if health_comp and health_comp.is_dead:
		return
	Sfx.voice(self)


func _on_died() -> void:
	Sfx.play(self, Sfx.Id.PLAYER_DEATH)
	play_animation(&"Muerte")


func _on_health_changed(current: float, maximum: float) -> void:
	if swarm:
		swarm.set_health(current / maxf(maximum, 1.0))


## Velocidad por su propio pie, sin el arrastre de las cintas transportadoras.
func own_velocity() -> Vector2:
	var component := get_node_or_null("VelocityComponentProta")
	return component.own_velocity() if component and component.has_method("own_velocity") else velocity
