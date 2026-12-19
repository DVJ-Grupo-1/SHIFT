class_name ScreenFX
extends CanvasLayer
## Posprocesado de monitor CRT que reacciona a la partida.
##
## Base fija y sutil (líneas de barrido, viñeta, algo de curvatura y de
## separación de colores) más picos breves: un tirón al infectar o salir de un
## cuerpo, barrido marcado y tinte rojo en alarma, bandas rotas y pérdida de
## señal al morir, y un fogonazo en el remate del último enemigo.
##
## Es un único nodo colgado de la raíz (sobrevive a los cambios de escena) en la
## capa 8: por encima del mundo y de la viñeta de alarma, por debajo del HUD y de
## los menús, que así se leen nítidos. Se gradúa con el ajuste «Efecto de
## pantalla»; «Reducir destellos» quita los picos.

enum Kick { POSSESS, EJECT, REJECT, DEATH, FINISHER }

const NODE_NAME := "ScreenFX"
const LAYER := 8
## Apagado al morir: espera tras la muerte, duración del cierre y de la vuelta
## de la señal cuando nadie la retiene. Espera + cierre = LevelFlow.DEATH_DELAY.
const OFF_DELAY := 0.5
const OFF_TIME := 0.7
const OFF_RETURN := 0.3
## Tras apagarse en la derrota, la señal vuelve débil (oscura): lo que tarda.
const DEAD_RETURN := 0.9

const SHADER_CODE := "
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float base = 1.0;    // intensidad del monitor en reposo
uniform float curve = 1.0;   // curvatura del cristal
uniform float glitch = 0.0;  // tirón: desplazamiento y separación de colores
uniform float tear = 0.0;    // bandas rotas
uniform float alarm = 0.0;   // 0 calma, 1 alarma
uniform float dim = 0.0;     // señal débil tras morir: imagen apagada y sin color
uniform float off = 0.0;     // pérdida de señal: la imagen se cierra en una línea
uniform float flash = 0.0;   // fogonazo
uniform float clock = 0.0;   // segundos reales

float hash(float n) {
	return fract(sin(n * 91.3458) * 47453.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv * 2.0 - 1.0;
	// Cristal abombado: las esquinas se meten un poco hacia dentro
	c *= 1.0 + curve * 0.022 * dot(c.yx, c.yx);
	uv = c * 0.5 + 0.5;

	// Bandas que se desplazan de lado (señal rota)
	float band = floor(uv.y * 26.0);
	float step_time = floor(clock * 24.0);
	float broken = step(0.55, hash(band * 1.7 + step_time));
	uv.x += (hash(band + step_time * 3.1) - 0.5) * 0.09 * tear * broken;
	// Tirón: toda la imagen da un latigazo y tiembla línea a línea
	uv.x += glitch * 0.012 * sin(clock * 90.0) + glitch * 0.002 * sin(uv.y * 700.0 + clock * 60.0);
	uv.x += alarm * 0.0006 * sin(clock * 47.0 + uv.y * 30.0);

	float spread = base * 0.0007 * (0.4 + dot(c, c)) + glitch * 0.007 + tear * 0.003 + alarm * 0.0005;
	vec3 color;
	color.r = texture(screen, uv + vec2(spread, 0.0)).r;
	color.g = texture(screen, uv).g;
	color.b = texture(screen, uv - vec2(spread, 0.0)).b;

	// Líneas de barrido, una cada tres píxeles de pantalla, que bajan despacio
	float line = 0.5 + 0.5 * sin((FRAGCOORD.y + clock * 9.0) * 2.0944);
	color *= 1.0 - base * (0.1 + 0.1 * alarm) * line;
	// Viñeta
	color *= 1.0 - base * 0.3 * pow(clamp(length(c) * 0.72, 0.0, 1.0), 3.0);
	// Alarma: la pantalla tira a rojo
	color.r += alarm * 0.035;
	color.gb *= 1.0 - alarm * 0.07;
	color += flash * vec3(0.2, 0.17, 0.1);

	// Señal débil: la imagen vuelve oscura, casi sin color y con nieve
	float grey = dot(color, vec3(0.3, 0.59, 0.11));
	color = mix(color, mix(vec3(grey), color, 0.35) * 0.55, dim);
	color += dim * 0.03 * (hash(floor(FRAGCOORD.y / 3.0) * 13.7 + floor(FRAGCOORD.x / 3.0) + floor(clock * 20.0)) - 0.5);

	// Fuera del cristal, negro
	float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
	// Pérdida de señal: la imagen se aplasta hasta una línea brillante
	// (hasta 0.75 se cierra en vertical; después la línea se encoge y se apaga)
	float squeeze = smoothstep(0.0, 0.75, off);
	float shrink = smoothstep(0.75, 1.0, off);
	float open = max(1.0 - squeeze * squeeze, 0.006);
	float kept = step(abs(c.y), open) * step(abs(c.x), 1.0 - shrink);
	vec3 glow = vec3(squeeze * squeeze * 0.5);
	color = mix(color, (color + glow) * kept * (1.0 - shrink * shrink), step(0.001, off));
	COLOR = vec4(color * inside, 1.0);
}
"

var _rect: ColorRect
var _material: ShaderMaterial
var _clock: float = 0.0
var _glitch: float = 0.0
var _tear: float = 0.0
var _flash: float = 0.0
var _alarm: float = 0.0
## Pérdida de señal: segundos que faltan para que empiece y avance (0-1).
var _off_wait: float = -1.0
var _off: float = 0.0
var _dim: float = 0.0
var _black: float = 0.0
var _level: int = -1
var _search_in: float = 0.0
var _possession: PossessionComponent
var _health: HealthComponent
var _had_host: bool = false


## Crea el efecto si aún no existe (lo llama el autoload de sonido al arrancar).
static func ensure(context: Node) -> void:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return
	var root := context.get_tree().root
	if root.get_node_or_null(NODE_NAME):
		return
	var fx := ScreenFX.new()
	fx.name = NODE_NAME
	root.add_child.call_deferred(fx)


## Dispara un pico del efecto. No hace nada si está apagado en ajustes.
static func kick(context: Node, kind: Kick) -> void:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return
	var fx := context.get_tree().root.get_node_or_null(NODE_NAME) as ScreenFX
	if fx:
		fx._kick(kind)


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	var shader := Shader.new()
	shader.code = SHADER_CODE
	_material = ShaderMaterial.new()
	_material.shader = shader
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _material
	add_child(_rect)


## ¿Hay un nivel en derrota (o a punto de mostrarla) que recoja el apagado?
func _in_defeat() -> bool:
	var flow := get_tree().get_first_node_in_group(LevelFlow.GROUP) as LevelFlow
	return flow != null and flow.phase == LevelFlow.Phase.DEFEAT


func _kick(kind: Kick) -> void:
	# «Reducir destellos» deja solo la base y el tinte de alarma
	if _level <= 0 or GameSettings.reduce_flashes():
		return
	var power := 0.6 if _level == 1 else 1.0
	match kind:
		Kick.POSSESS:
			_glitch = maxf(_glitch, 1.0 * power)
		Kick.EJECT:
			_glitch = maxf(_glitch, 0.6 * power)
		Kick.REJECT:
			_glitch = maxf(_glitch, 0.3 * power)
		Kick.FINISHER:
			_glitch = maxf(_glitch, 1.0 * power)
			_flash = maxf(_flash, 1.0 * power)
			_tear = maxf(_tear, 0.5 * power)
		Kick.DEATH:
			_tear = maxf(_tear, 1.0 * power)
			_glitch = maxf(_glitch, 0.8 * power)
			# Primero se rompe la imagen; el apagado llega un momento después
			# y termina justo cuando LevelFlow saca «CONEXIÓN PERDIDA»
			_off_wait = OFF_DELAY
			_off = 0.0
			_dim = 0.0
			_black = 0.0


func _process(delta: float) -> void:
	# Tiempo real: ni la cámara lenta ni la pausa lo frenan
	var real := delta / maxf(Engine.time_scale, 0.01)
	_clock = fmod(_clock + real, 600.0)
	var level := clampi(int(GameSettings.value("screen_fx")), 0, 2)
	if level != _level:
		_level = level
		_rect.visible = level > 0
	if _level <= 0:
		return

	_search_in -= real
	if _search_in <= 0.0:
		_search_in = 0.25
		_find_references()
	_watch_game()

	_glitch = move_toward(_glitch, 0.0, real / 0.18)
	_flash = move_toward(_flash, 0.0, real / 0.3)
	_tear = move_toward(_tear, 0.0, real / 0.55)
	if _off_wait >= 0.0:
		_off_wait = maxf(_off_wait - real, 0.0)
		if _off_wait <= 0.0:
			_off = minf(_off + real / OFF_TIME, 1.0)
			# Mientras se cierra, la imagen sigue rota
			_tear = maxf(_tear, 0.35 * (1.0 - _off))
			# Apagada bajo el cartel de derrota hasta que el nivel se reinicia o
			# se sale; si no hay nivel que la recoja (el menú), la señal vuelve
			if _off >= 1.0:
				# Ya en negro: bajo el cartel de derrota la señal vuelve débil,
				# para que se siga viendo el nivel; si el cartel no llega (el
				# menú), vuelve entera tras un instante
				_black += real
				if _in_defeat():
					_dim = 1.0
					_off_wait = -1.0
				elif _black > 0.3:
					_off_wait = -1.0
	elif _off > 0.0:
		_off = move_toward(_off, 0.0, real / (DEAD_RETURN if _dim > 0.0 else OFF_RETURN))
	# La señal débil dura lo que dure la derrota (hasta reiniciar o salir)
	if _dim > 0.0 and _off_wait < 0.0 and not _in_defeat():
		_dim = 0.0
	var off := _off

	var director := get_tree().get_first_node_in_group(AlertDirector.GROUP) as AlertDirector
	var in_alarm := director != null and director.mode == AlertDirector.Mode.COMBAT
	_alarm = move_toward(_alarm, 1.0 if in_alarm else 0.0, real / 0.4)

	_material.set_shader_parameter(&"base", 0.5 if _level == 1 else 1.0)
	_material.set_shader_parameter(&"curve", 0.0 if _level == 1 else 1.0)
	_material.set_shader_parameter(&"glitch", _glitch)
	_material.set_shader_parameter(&"tear", _tear)
	_material.set_shader_parameter(&"flash", _flash)
	_material.set_shader_parameter(&"alarm", _alarm * (0.6 if _level == 1 else 1.0))
	_material.set_shader_parameter(&"off", off)
	_material.set_shader_parameter(&"dim", _dim)
	_material.set_shader_parameter(&"clock", _clock)


## Jugador de la escena actual: su posesión y su vida (cambian con cada escena).
func _find_references() -> void:
	var possession := PossessionComponent.find(self)
	if possession == _possession:
		return
	_possession = possession
	_had_host = false
	_health = null
	if _possession == null:
		return
	_health = _possession.get_parent().get_node_or_null("HealthComponent") as HealthComponent
	if _health:
		_health.died.connect(_kick.bind(Kick.DEATH))
	_possession.rejected.connect(func(_enemy: Node) -> void: _kick(Kick.REJECT))


## Entrar en un cuerpo y salir de él se notan como un tirón de la imagen.
func _watch_game() -> void:
	if not is_instance_valid(_possession):
		_possession = null
		return
	var has_host := is_instance_valid(_possession.current_host)
	if has_host != _had_host:
		_kick(Kick.POSSESS if has_host else Kick.EJECT)
	_had_host = has_host
