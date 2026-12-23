class_name AlertDirector
extends Node
## Director de alarma: decide si el nivel está en calma o en combate y vuelve
## frenéticos el ambiente y la jugabilidad mientras persiguen al jugador.
##
## Hay uno por escena y se crea solo la primera vez que alguien lo pide
## ([method get_instance]); no hace falta añadirlo a mano ni como autoload.

signal mode_changed(mode: Mode)

enum Mode { CALM, COMBAT }

const GROUP := &"alert_director"

## Segundos sin que ningún enemigo vea al jugador para volver a la calma.
@export var calm_delay: float = 4.0
## Segundos que tarda el estado En guardia en aplicarse a los enemigos tras poseer uno (el cartel del HUD cambia al instante).
@export var possession_guard_delay: float = 0.5

@export_group("Combat Multipliers")
@export var enemy_speed: float = 1.3
@export var enemy_attack_speed: float = 1.25
@export var player_speed: float = 1.15

@export_group("Feel")
## Micro-pausa al ser detectado (segundos reales). 0 la desactiva.
@export var hit_stop_duration: float = 0.08
@export var detection_shake: float = 5.0
@export var vignette_color: Color = Color(1.0, 0.1, 0.1, 0.35)

var mode: Mode = Mode.CALM
## La alarma ya ha saltado alguna vez en este nivel. Desde entonces los enemigos
## saben que el jugador anda por ahí: si lo ven, atacan sin sorprenderse.
## Dura hasta que se recarga el nivel.
var alarm_raised: bool = false
## Cartel visual inmediato de En guardia (se activa al instante al poseer, aunque el efecto práctico tarde [member possession_guard_delay] s).
var visual_on_guard: bool = false
## 0 = calma, 1 = combate; transición suave que usan luz, viñeta y partículas.
var intensity: float = 0.0

var _calm_timer: float = 0.0
var _possession_guard_timer: float = -1.0
var _refresh_timer: float = 0.0
var _pulse_time: float = 0.0
var _shake_strength: float = 0.0
var _vignette: TextureRect


## Devuelve el director de la escena actual, creándolo si aún no existe.
static func get_instance(context: Node) -> AlertDirector:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return null
	var tree := context.get_tree()
	var director := tree.get_first_node_in_group(GROUP) as AlertDirector
	if director:
		return director
	director = AlertDirector.new()
	director.name = "AlertDirector"
	var host: Node = tree.current_scene if tree.current_scene else tree.root
	host.add_child(director)
	return director


## ¿Está activo el modo alarma (COMBAT) ahora mismo en el nivel?
static func is_alarm_active(context: Node) -> bool:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return false
	var director := context.get_tree().get_first_node_in_group(GROUP) as AlertDirector
	return director != null and director.mode == Mode.COMBAT


## ¿Ha saltado ya la alarma en este nivel? No crea el director si aún no existe.
static func alarm_was_raised(context: Node) -> bool:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return false
	var director := context.get_tree().get_first_node_in_group(GROUP) as AlertDirector
	return director != null and director.alarm_raised


## Sacude la cámara activa. Se puede llamar desde cualquier nodo del árbol.
static func shake_camera(context: Node, strength: float) -> void:
	var director := get_instance(context)
	if director:
		director._shake_strength = maxf(director._shake_strength, strength * GameSettings.shake_scale())


func _ready() -> void:
	add_to_group(GROUP)
	_create_vignette()


func _exit_tree() -> void:
	# time_scale es global: que nunca sobreviva a la escena (p. ej. al reiniciar el nivel)
	Engine.time_scale = 1.0


## Un enemigo acaba de detectar al jugador.
func report_alert(source: VisionNode) -> void:
	_calm_timer = calm_delay
	_possession_guard_timer = -1.0
	var first_time := not alarm_raised
	alarm_raised = true
	visual_on_guard = true
	if mode == Mode.COMBAT:
		return
	mode = Mode.COMBAT
	# La primera vez salta la alarma entera; al reengancharse, más floja
	Sfx.play(self, Sfx.Id.ALARM, null, 1.0, 0.0 if first_time else -7.0)
	_apply_multipliers()
	# El golpe de efecto (micro-pausa, sacudida, destello) es solo para la primera
	# detección del nivel; las siguientes entran en combate sin interrumpir.
	if first_time:
		_hit_stop()
		_shake_strength = maxf(_shake_strength, detection_shake * GameSettings.shake_scale())
		if is_instance_valid(source):
			GlowLight.flash(self, source.global_position, AlertIndicator.ALERT_COLOR, 140.0, 0.35)
	mode_changed.emit(mode)


## El jugador acaba de poseer a un enemigo: el cartel muestra En guardia al instante
## y el efecto práctico se activa tras [member possession_guard_delay] segundos.
func notify_possession() -> void:
	if alarm_raised or mode == Mode.COMBAT:
		return
	visual_on_guard = true
	if possession_guard_delay <= 0.0:
		alarm_raised = true
		_possession_guard_timer = -1.0
	elif _possession_guard_timer < 0.0:
		_possession_guard_timer = possession_guard_delay


func is_visually_on_guard() -> bool:
	return alarm_raised or visual_on_guard


## Un enemigo sigue viendo al jugador: la alarma no se apaga.
func report_sighting() -> void:
	if mode == Mode.COMBAT:
		_calm_timer = calm_delay


func _process(delta: float) -> void:
	if _possession_guard_timer >= 0.0:
		_possession_guard_timer -= delta
		if _possession_guard_timer <= 0.0:
			_possession_guard_timer = -1.0
			alarm_raised = true

	if mode == Mode.COMBAT:
		_calm_timer -= delta
		if _calm_timer <= 0.0:
			_calm_down()
		else:
			# Reaplica cada poco: los enemigos cambian (poseídos, recién creados...)
			_refresh_timer -= delta
			if _refresh_timer <= 0.0:
				_refresh_timer = 0.25
				_apply_multipliers()

	var target := 1.0 if mode == Mode.COMBAT else 0.0
	intensity = move_toward(intensity, target, delta * (4.0 if target > intensity else 1.2))
	_update_atmosphere(delta)
	_update_shake(delta)


func _calm_down() -> void:
	mode = Mode.CALM
	_apply_multipliers()
	LastSeenGhost.clear(self)
	# Con el nivel en calma, un huésped descubierto vuelve a pasar por un robot más
	var possession := PossessionComponent.find(self)
	if possession:
		possession.restore_cover()
	mode_changed.emit(mode)


func _apply_multipliers() -> void:
	var in_combat := mode == Mode.COMBAT

	for node in get_tree().get_nodes_in_group(VisionNode.GROUP):
		var vision := node as VisionNode
		if vision == null:
			continue
		# Un enemigo poseído es el jugador: recibe su bonus de velocidad, no el de enemigo
		var speed := 1.0
		var attack_speed := 1.0
		if in_combat:
			speed = player_speed if vision.is_possessed else enemy_speed
			attack_speed = 1.0 if vision.is_possessed else enemy_attack_speed
		var body := vision.get_parent()
		for child in body.get_children():
			if child is VelocityComponent:
				child.combat_multiplier = speed
			elif child is MeleeAttackComponent:
				child.combat_multiplier = attack_speed

	for player in get_tree().get_nodes_in_group("player"):
		for child in player.get_children():
			if child is VelocityComponentProta:
				child.combat_multiplier = player_speed if in_combat else 1.0


func _hit_stop() -> void:
	if hit_stop_duration <= 0.0:
		return
	Engine.time_scale = 0.05
	# ignore_time_scale = true: el temporizador corre en tiempo real
	await get_tree().create_timer(hit_stop_duration, true, false, true).timeout
	Engine.time_scale = 1.0


func _update_atmosphere(delta: float) -> void:
	_pulse_time += delta
	var pulse := 0.6 + 0.4 * sin(_pulse_time * 9.0)
	if GameSettings.reduce_flashes():
		pulse = 0.8 # alarma fija, sin parpadeo

	_vignette.visible = intensity > 0.0
	_vignette.modulate = Color(vignette_color.r, vignette_color.g, vignette_color.b, vignette_color.a * intensity * pulse)

	var lighting := get_tree().get_first_node_in_group(LevelLighting.GROUP) as LevelLighting
	if lighting:
		lighting.alarm_intensity = intensity
	for node in get_tree().get_nodes_in_group(EnvironmentParticles.GROUP):
		(node as EnvironmentParticles).set_alarm(intensity)


func _update_shake(delta: float) -> void:
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return
	if _shake_strength <= 0.05:
		_shake_strength = 0.0
		camera.offset = Vector2.ZERO
		return
	camera.offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake_strength
	_shake_strength = lerpf(_shake_strength, 0.0, clampf(12.0 * delta, 0.0, 1.0))


func _create_vignette() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)

	_vignette = TextureRect.new()
	_vignette.texture = LightTextures.vignette()
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.visible = false
	layer.add_child(_vignette)
