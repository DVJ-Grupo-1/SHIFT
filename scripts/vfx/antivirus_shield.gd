class_name AntivirusShield
extends Node2D
## Marca visual de un enemigo al que no se puede poseer: un anillo de píxeles
## que gira a su alrededor mientras rechaza la posesión.
##
## Hay dos motivos, y un escudo por cada uno:
## - Antivirus: cuando ya solo quedan vivos enemigos con antivirus, el escudo se
##   rompe con un chispazo y desaparece; a partir de ahí se les puede poseer.
## - Cuerpo recién dejado ([member repeat_lock]): el último cuerpo que llevó el
##   virus no admite otra posesión hasta que pase por otro. El anillo aparece al
##   salir de él y, cuando la regla se levanta, mengua deprisa hasta desaparecer.

const COLOR := Color(1.0, 0.3, 0.25)
const RADIUS := 15.0
const SEGMENTS := 10
## Segundos que tarda el anillo del cuerpo recién dejado en formarse y en menguar.
const GROW_TIME := 0.18
const SHRINK_TIME := 0.22

## El anillo marca el cuerpo recién dejado en vez de un antivirus.
var repeat_lock: bool = false

var _host: Node2D
var _time: float = 0.0
var _active: bool = true
## Tamaño del anillo: 0 = desaparecido, 1 = entero.
var _strength: float = 1.0


func _ready() -> void:
	_host = get_parent() as Node2D
	z_index = ParticleFX.Z_INDEX - 2
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded
	if repeat_lock:
		_active = false
		_strength = 0.0
		visible = false


func _process(delta: float) -> void:
	_time += delta
	if repeat_lock:
		_active = _locked_out()
		var time := GROW_TIME if _active else SHRINK_TIME
		_strength = move_toward(_strength, 1.0 if _active else 0.0, delta / time)
		visible = _strength > 0.0
		if visible:
			queue_redraw()
		return
	var protected := PossessionComponent.is_protected(_host)
	if _active and not protected:
		# El escudo cae: se ve y se oye que ese cuerpo ya es vulnerable
		ParticleFX.burst(self, ParticleFX.Kind.ELECTRIC, global_position, Vector2.ZERO, COLOR)
		Sfx.play(self, Sfx.Id.SHOCK, global_position)
		GlowLight.flash(self, global_position, COLOR, 70.0, 0.35)
	_active = protected
	visible = protected
	queue_redraw()


## ¿Rechaza el cuerpo al virus por ser el que acaba de dejar? Mientras lo lleva
## puesto no cuenta, ni una vez muerto.
func _locked_out() -> bool:
	var possession := PossessionComponent.find(self)
	if possession == null or possession.current_host == _host:
		return false
	var health := _host.get_node_or_null("HealthComponent") as HealthComponent
	if health and health.is_dead:
		return false
	return possession.is_repeat(_host)


func _draw() -> void:
	var spin := _time * 1.6
	# Al menguar, el anillo se cierra sobre el cuerpo y sus píxeles se apagan
	var radius := RADIUS * lerpf(0.35, 1.0, _strength)
	var color := Color(COLOR, _strength)
	for i in SEGMENTS:
		var angle := spin + TAU * i / SEGMENTS
		var point := (Vector2(cos(angle), sin(angle) * 0.85) * radius).round()
		draw_rect(Rect2(point - Vector2.ONE, Vector2(2.0, 2.0)), color)
