class_name AntivirusShield
extends Node2D
## Marca visual de un enemigo con antivirus: un anillo de píxeles que gira a su
## alrededor mientras rechaza la posesión. Cuando ya solo quedan vivos enemigos
## con antivirus, el escudo se rompe y desaparece: a partir de ahí se les puede poseer.

const COLOR := Color(1.0, 0.3, 0.25)
const RADIUS := 15.0
const SEGMENTS := 10

var _host: Node2D
var _time: float = 0.0
var _active: bool = true


func _ready() -> void:
	_host = get_parent() as Node2D
	z_index = ParticleFX.Z_INDEX - 2
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded


func _process(delta: float) -> void:
	_time += delta
	var protected := PossessionComponent.is_protected(_host)
	if _active and not protected:
		# El escudo cae: se ve y se oye que ese cuerpo ya es vulnerable
		ParticleFX.burst(self, ParticleFX.Kind.ELECTRIC, global_position, Vector2.ZERO, COLOR)
		Sfx.play(self, Sfx.Id.SHOCK, global_position)
		GlowLight.flash(self, global_position, COLOR, 70.0, 0.35)
	_active = protected
	visible = protected
	queue_redraw()


func _draw() -> void:
	var spin := _time * 1.6
	for i in SEGMENTS:
		var angle := spin + TAU * i / SEGMENTS
		var point := (Vector2(cos(angle), sin(angle) * 0.85) * RADIUS).round()
		draw_rect(Rect2(point - Vector2.ONE, Vector2(2.0, 2.0)), COLOR)
