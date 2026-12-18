class_name LevelDoor
extends StaticBody2D
## Compuerta: bloque macizo que corta el paso, la luz y la visión hasta que se
## abre. La abre un [LevelSwitch] que la tenga en su lista o, si
## [member opens_with_all_nodes] está activo, completar todos los nodos de la zona.

signal opened

const GROUP := &"level_doors"

## Tamaño de la compuerta en píxeles (el origen del nodo es su centro).
@export var size: Vector2 = Vector2(16.0, 48.0)
## Es el sello de la zona: se abre sola cuando todos los HackNode están activos.
@export var opens_with_all_nodes: bool = false

var is_open: bool = false

var _shape: CollisionShape2D
var _occluder: LightOccluder2D
var _check_timer: float = 0.0
## 1 = cerrada del todo, 0 = recogida. Lo anima la apertura.
var _closed_amount: float = 1.0


func _ready() -> void:
	add_to_group(GROUP)
	collision_layer = 1 # World: para los cuerpos, las balas y la visión
	collision_mask = 0
	z_index = -1

	_shape = CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	_shape.shape = rect
	add_child(_shape)

	_occluder = LightOccluder2D.new()
	var polygon := OccluderPolygon2D.new()
	var half := size * 0.5
	polygon.polygon = PackedVector2Array([-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)])
	_occluder.occluder = polygon
	add_child(_occluder)

	set_physics_process(opens_with_all_nodes)


func _physics_process(delta: float) -> void:
	_check_timer -= delta
	if _check_timer > 0.0:
		return
	_check_timer = 0.25
	if HackNode.total(self) > 0 and HackNode.active_count(self) >= HackNode.total(self):
		open()


## Abre la compuerta. Con [param silent] aparece ya abierta (al restaurar una partida).
func open(silent: bool = false) -> void:
	if is_open:
		return
	is_open = true
	set_physics_process(false)
	_shape.set_deferred("disabled", true)
	_occluder.visible = false

	if silent:
		_closed_amount = 0.0
		queue_redraw()
		return

	var tween := create_tween()
	tween.tween_method(_set_closed_amount, 1.0, 0.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var color := _accent()
	ParticleFX.burst(self, ParticleFX.Kind.SPARKS, global_position + Vector2(0.0, size.y * 0.5), Vector2.UP, color)
	ParticleFX.burst(self, ParticleFX.Kind.ELECTRIC, global_position, Vector2.ZERO, color)
	Sfx.play(self, Sfx.Id.GATE, global_position)
	GlowLight.flash(self, global_position, color, maxf(size.x, size.y) * 1.6, 0.4)
	AlertDirector.shake_camera(self, 2.5)
	opened.emit()


func _set_closed_amount(value: float) -> void:
	_closed_amount = value
	queue_redraw()


func _accent() -> Color:
	return Color(0.35, 1.0, 0.6) if opens_with_all_nodes else Color(1.0, 0.75, 0.3)


func _draw() -> void:
	var half := size * 0.5
	var vertical := size.y >= size.x
	# La hoja se recoge hacia su borde superior (o izquierdo si es horizontal)
	var leaf := Rect2(-half, size)
	if vertical:
		leaf.size.y = size.y * _closed_amount
	else:
		leaf.size.x = size.x * _closed_amount
	if leaf.size.x < 1.0 or leaf.size.y < 1.0:
		# Abierta: solo queda el marco de donde sale
		draw_rect(Rect2(-half, Vector2(size.x, 2.0) if vertical else Vector2(2.0, size.y)), Color(0.2, 0.22, 0.32))
		return

	draw_rect(leaf, Color(0.13, 0.14, 0.22))
	draw_rect(leaf.grow(-2.0), Color(0.2, 0.22, 0.34))
	# Franjas de aviso con el color de lo que la abre
	var accent := _accent()
	var along := leaf.size.y if vertical else leaf.size.x
	var offset := 4.0
	while offset + 3.0 < along:
		var stripe := Rect2(leaf.position + Vector2(3.0, offset), Vector2(leaf.size.x - 6.0, 3.0)) if vertical \
				else Rect2(leaf.position + Vector2(offset, 3.0), Vector2(3.0, leaf.size.y - 6.0))
		draw_rect(stripe, accent)
		offset += 10.0
