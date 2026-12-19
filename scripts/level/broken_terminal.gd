class_name BrokenTerminal
extends Node2D
## Terminal de adorno del lobby: apagada o rota. No lleva a ningún nivel ni se
## puede poseer; guarda el sitio para niveles que aún no existen.
##
## Apagada, es el quiosco de siempre a oscuras. Rota, además está torcida, la
## pantalla parpadea de vez en cuando y suelta alguna chispa.
## En los mapas es la `x` (ver tools/build_levels.gd).

const TINT_OFF := Color(0.3, 0.33, 0.42)
const TINT_FLICKER := Color(0.75, 0.8, 0.9)
const SPARK_COLOR := Color(1.0, 0.7, 0.3)

## Rota: torcida, con parpadeo y chispas. Si no, solo apagada.
@export var broken: bool = false
## Inclinación de la terminal rota, en radianes (el signo decide hacia dónde).
@export var tilt: float = 0.16

var _sprite: Sprite2D
var _next_glitch: float = 0.0
var _flicker_left: float = 0.0


func _ready() -> void:
	z_index = -1
	var frame := AtlasTexture.new()
	frame.atlas = ExitTerminal.ATLAS
	frame.region = ExitTerminal.FRAME_REGION
	_sprite = Sprite2D.new()
	_sprite.texture = frame
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Como la terminal de verdad: el origen del nodo es el suelo
	_sprite.position = Vector2(0.0, ExitTerminal.FRAME_REGION.size.y * 0.5 - ExitTerminal.OPAQUE_BOTTOM)
	_sprite.modulate = TINT_OFF
	add_child(_sprite)
	if broken:
		# Gira alrededor de la base, que sigue apoyada, y se hunde un pelo
		rotation = tilt
		position.y += 1.0
		_next_glitch = randf_range(1.0, 4.0)
	else:
		set_process(false)


func _process(delta: float) -> void:
	if _flicker_left > 0.0:
		_flicker_left -= delta
		# Parpadeo nervioso mientras dura el fallo
		_sprite.modulate = TINT_FLICKER if int(_flicker_left * 30.0) % 2 == 0 else TINT_OFF
		if _flicker_left <= 0.0:
			_sprite.modulate = TINT_OFF
		return
	_next_glitch -= delta
	if _next_glitch > 0.0:
		return
	_next_glitch = randf_range(2.5, 7.0)
	_flicker_left = randf_range(0.15, 0.4)
	var screen := to_global(Vector2(0.0, -ExitTerminal.HEIGHT * 0.7))
	ParticleFX.burst(self, ParticleFX.Kind.SPARKS, screen, Vector2.UP, SPARK_COLOR)
	if not GameSettings.reduce_flashes():
		GlowLight.flash(self, screen, SPARK_COLOR, 40.0, 0.2)
