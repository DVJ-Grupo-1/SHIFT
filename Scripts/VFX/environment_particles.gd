class_name EnvironmentParticles
extends CPUParticles2D
## Emisor de partículas de entorno configurable desde el inspector.
##
## Añade un nodo CPUParticles2D a la escena, asígnale este script y elige un
## preset. Con [member follow_camera] el emisor acompaña a la cámara, de modo
## que un único nodo cubre el nivel entero (pensado para MOTES).

enum Preset {
	MOTES,  ## Motas flotantes de ambiente
	SPARKS, ## Chisporroteo (láseres, maquinaria, cables)
	PORTAL, ## Remolino alrededor de un portal
}

@export var preset: Preset = Preset.MOTES
@export var tint: Color = Color(0.55, 0.9, 1.0, 0.45)
## Mueve el emisor al centro de la cámara activa cada frame.
@export var follow_camera: bool = false
## Margen extra alrededor de la pantalla al seguir a la cámara (evita ver aparecer las motas).
@export var screen_margin: float = 1.25

const _KINDS := {
	Preset.MOTES: ParticleFX.Kind.MOTES,
	Preset.SPARKS: ParticleFX.Kind.SPARKS,
	Preset.PORTAL: ParticleFX.Kind.PORTAL,
}


func _ready() -> void:
	ParticleFX.configure(self, _KINDS[preset], Vector2.UP, tint)
	one_shot = false
	emitting = true
	set_process(follow_camera)
	if follow_camera:
		_follow_camera()
		# El preprocess ya se calculó en la posición antigua: se reinicia en la buena.
		restart()


func _process(_delta: float) -> void:
	_follow_camera()


func _follow_camera() -> void:
	var camera := get_viewport().get_camera_2d()
	if camera == null:
		return
	global_position = camera.get_screen_center_position()
	if emission_shape == EMISSION_SHAPE_RECTANGLE:
		var visible_size := get_viewport_rect().size / camera.zoom
		emission_rect_extents = visible_size * 0.5 * screen_margin
