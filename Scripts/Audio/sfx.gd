class_name Sfx
extends Node
## Sonido del juego: efectos, bucles y música, todo desde código.
##
## Igual que ParticleFX, se llama de forma estática desde donde pasa algo:
## [codeblock]
## Sfx.play(self, Sfx.Id.SHOTGUN, muzzle.global_position)   # efecto con posición
## Sfx.play(self, Sfx.Id.BLIP)                               # efecto sin posición (interfaz)
## var hum := Sfx.loop(self, Sfx.Id.CHARGE, self)            # bucle que sigue a un nodo
## Sfx.stop(hum)                                             # ...y se apaga con un fundido
## [/codeblock]
##
## Para que nada suene plano, cada efecto sale con el tono y el volumen un poco
## distintos cada vez (nunca dos veces seguidas igual), algunos eligen al azar
## entre varios trozos del mismo fichero y, a cámara lenta, todo baja de tono.
##
## Los ficheros son los de [constant DIR]. Varios son grabaciones largas: en
## [method _catalog] se dice qué trozo de cada uno se usa.
##
## La música la lleva sola: menú, lobby, nivel y combate (según AlertDirector).
##
## Hay una instancia siempre viva, el autoload [code]SfxHub[/code]: de ella
## cuelgan los reproductores, la música y el sonido de los botones.

enum Id {
	# --- Virus ---
	JUMP, DOUBLE_JUMP, LAND, DASH, POSSESS, EJECT, FORCED_EJECT, BLOCKED, PLAYER_DEATH, SPAWN, VOICE,
	# --- Armas ---
	SHOTGUN, PULSE, TURRET, LASER, CHARGE_UP, ZAP, DISCHARGE, SWOOP, IMPACT, DRONE_ZAP, DRONE_WHOOSH,
	# --- Robots ---
	STEP, ROBOT_DEATH, ALARM,
	# --- Nivel ---
	PISTON_SLAM, STEAM, DOOR, GATE, PORTAL, UNLOCK, LEVEL_DONE, ACTIVATE, CHECKPOINT, SHOCK,
	# --- Interfaz ---
	UI_HOVER, UI_CLICK, GLITCH,
	# --- Bucles ---
	CHARGE, SLOW_TIME, LASER_HUM, ALARM_LOOP, HACK_LOOP,
	# --- Música y ambiente ---
}

const DIR := "res://Art/SFX SHIFT/SFX SHIFT/"
const BUS_SFX := &"SFX"
const BUS_MUSIC := &"Music"
const HUB_NAME := "SfxHub"
## Hasta dónde se oye un efecto con posición, en píxeles.
const HEARING_DISTANCE := 620.0
## Dos golpes del mismo efecto más juntos que esto cuentan como uno solo.
const MIN_GAP_MSEC := 45
## Sonidos que nunca se colocan en el mundo aunque se les dé una posición: con
## la distancia a la cámara perdían entre 6 y 14 dB y no se notaban (y en el
## menú, que se dibuja en un lienzo aparte, la posición ni siquiera casa).
const UNPLACED: Array[Id] = [Id.POSSESS]
## Cuánto baja el tono con el tiempo ralentizado (0 = nada, 1 = todo lo que se ralentiza).
const SLOW_MOTION_PITCH := 0.4
## Música: bucles ya recortados y nivelados (todos a −16 dB RMS) en esta carpeta.
## Salen de las canciones de Art/SFX SHIFT (ver LEEME, «Sonido»).
const MUSIC_DIR := "res://Art/Musica/"
const MUSIC_MENU := "menu.ogg"
const MUSIC_LOBBY := "lobby.ogg"
## Reservado para cuando haya un jefe: ahora mismo no suena en ningún sitio.
const MUSIC_BOSS := "combate.ogg"
## Los niveles se reparten estos temas por su posición en la secuencia.
const MUSIC_LEVELS: Array[String] = ["nivel_a.ogg", "nivel_b.ogg", "nivel_c.ogg"]
## Volumen del tema de la escena en calma, y de ese mismo tema con la alarma.
const MUSIC_CALM_DB := -19.0
const MUSIC_COMBAT_DB := -13.0
## En un nivel en calma la música suena algo apagada; con la alarma se abre.
const MUSIC_CALM_HZ := 2200.0
const MUSIC_OPEN_HZ := 18000.0
const MUSIC_FADE := 1.2
## Alarma: un pitido que se apaga solo (1,5 s). Está fuera de DIR, de ahí la ruta entera.
const ALARM_FILE := "res://Art/SFX SHIFT/beetpro-alarm-police-fire-ambulance-etc-sound-effect-26-11504.mp3"
## Techo del bus de efectos: varios a la vez no recortan.
const SFX_CEILING_DB := -4.0
## Voces simultáneas del mismo efecto; la más antigua se corta.
const MAX_VOICES := 3
## Voz del virus (rueda del ratón): ver [method voice].
const VOICE_DIR := "res://Art/SFX SHIFT/prota/"
## Pulsaciones más juntas que esto no vuelven a sonar.
const VOICE_GAP_MSEC := 140
## Tono base de cada frase: de casi una octava abajo a casi una arriba.
const VOICE_PITCH_MIN := 0.62
const VOICE_PITCH_MAX := 1.75

static var _defs: Dictionary = {}
static var _last_pitch: Dictionary = {}
static var _last_time: Dictionary = {}
static var _last_slice: Dictionary = {}
## Id -> reproductores vivos de ese efecto, del más antiguo al más nuevo.
static var _voices: Dictionary = {}
## Voz del virus: última frase, último remix, último tono y toma en curso.
static var _voice_last: int = -1
static var _voice_mode: int = -1
static var _voice_take: int = 0
static var _voice_pitch: float = 1.0

## Bucle de música que suena ahora mismo y el de ambiente, con su Id.
## Tema de la escena (menú, lobby o nivel) y sirena de fondo de la alarma.
var _music: AudioStreamPlayer
var _music_file: String = ""
var _siren: Node
## 0 = calma, 1 = alarma. La intensidad va hacia ahí poco a poco.
var _music_heat: float = 0.0
## 0 = filtro cerrado (nivel en calma), 1 = abierto.
var _music_open: float = 1.0
var _music_filter: AudioEffectLowPassFilter
## Ficheros ya cargados. En la instancia y no estáticos: así se sueltan al cerrar el juego.
var _streams: Dictionary = {}


# --- Catálogo -----------------------------------------------------------------

## Trozo de un fichero. [param from] y [param length] en segundos (length 0 =
## hasta el final), [param db] de volumen, [param vary] cuánto baila el tono
## (0.08 = ±8 %) y [param pitch] el tono base.
static func _clip(file: String, from: float = 0.0, length: float = 0.0, db: float = 0.0, vary: float = 0.06, pitch: float = 1.0) -> Dictionary:
	return {"file": file, "slices": [Vector2(from, length)], "db": db, "vary": vary, "pitch": pitch}


## Como [method _clip], pero eligiendo cada vez uno de varios trozos (x = inicio, y = duración).
static func _clips(file: String, slices: Array, db: float = 0.0, vary: float = 0.06, pitch: float = 1.0) -> Dictionary:
	return {"file": file, "slices": slices, "db": db, "vary": vary, "pitch": pitch}


static func _catalog() -> Dictionary:
	var glitch_a := "estudiocoati-glitch_29-227100.mp3"
	var glitch_b := "estudiocoati-glitch_37-227107.mp3"
	var steam := "freesound_community-air-or-steam-pressure-release-29600.mp3"
	var blip := "lucadialessandro-arcade-8bit-fx-159064.mp3"
	var pulse := "rescopicsound-sci-fi-weapon-shoot-firing-pulse-tm-01-233821.mp3"
	var crash := "dragon-studio-car-crash-sound-376882.mp3"
	var shock := "freesound_community-075681_electric-shock-33018.mp3"
	var step := "abdalrahman_bm-8-bit-gravel-footsteps-1-408582.mp3"
	var weld := "freesound_community-laser-weld-103309.mp3"
	var shield := "freesound_community-doctor-strange-magic-circle-shield-sound-effect-38335.mp3"
	return {
		# El virus es código: pitidos de 8 bits y chasquidos de glitch, nada orgánico
		Id.JUMP: _clips(blip, [Vector2(0.0, 0.06), Vector2(0.04, 0.06), Vector2(0.08, 0.06)], -16.0, 0.08, 1.45),
		Id.DOUBLE_JUMP: _clips(glitch_a, [Vector2(0.4, 0.1), Vector2(0.6, 0.1)], -19.0, 0.08, 1.5),
		# Solo trozos que nacen del silencio: uno cortado a mitad de ráfaga suena a zumbido
		Id.LAND: _clips(glitch_b, [Vector2(0.76, 0.12), Vector2(2.5, 0.1)], -10.0, 0.12, 0.75),
		Id.DASH: _clip(glitch_b, 0.24, 0.5, -15.0, 0.07, 1.15),
		Id.POSSESS: _clip(glitch_a, 1.0, 0.68, -10.0, 0.06),
		# Salir de un cuerpo: una de seis variantes distorsionadas (tools/build_salir.py), bajita y con el tono bailando
		# Once variantes en huecos de 0,6 s (tools/build_salir.py); nunca dos iguales seguidas
		Id.EJECT: _clips("salir_distorsionado.wav", [Vector2(0.0, 0.5), Vector2(0.6, 0.38), Vector2(1.2, 0.45), Vector2(1.8, 0.35), Vector2(2.4, 0.32), Vector2(3.0, 0.25), Vector2(3.6, 0.25), Vector2(4.2, 0.15), Vector2(4.8, 0.5), Vector2(5.4, 0.3), Vector2(6.0, 0.21)], -13.0, 0.16, 1.0),
		Id.FORCED_EJECT: _clip(shock, 0.04, 0.5, -19.0, 0.08, 1.2),
		Id.BLOCKED: _clips(glitch_b, [Vector2(2.68, 0.3), Vector2(3.04, 0.3)], -11.0, 0.08, 0.8),
		Id.PLAYER_DEATH: _clip("8doxo-glitch-creepy-impact-sfx-231247.mp3", 0.04, 1.2, -1.0, 0.04),
		Id.SPAWN: _clip(glitch_b, 1.18, 0.75, -15.0, 0.05),
		# Entrada de trámite: la voz no sale de aquí sino de _voice_bank()
		Id.VOICE: _clip(VOICE_DIR + "kuzu420-err-393448.mp3", 0.22, 0.38, 5.5, 0.0),

		Id.SHOTGUN: _clip("dragon-studio-cinematic-shotgun-with-reload-467480.mp3", 0.58, 1.0, -17.0, 0.07),
		Id.PULSE: _clip(pulse, 0.05, 0.0, -17.0, 0.08, 0.8),
		Id.TURRET: _clip(pulse, 0.08, 0.4, -19.0, 0.05, 1.35),
		Id.LASER: _clips("freesound_community-lasergun-35817.mp3", [Vector2(0.0, 0.7), Vector2(3.9, 0.7), Vector2(8.0, 0.7), Vector2(11.92, 0.7)], -6.0, 0.07),
		Id.CHARGE_UP: _clip(weld, 0.4, 0.45, -7.0, 0.06, 1.3),
		Id.ZAP: _clip("biww-short-electric-561891.mp3", 0.14, 0.65, -9.0, 0.1),
		Id.DISCHARGE: _clip("dragon-studio-electric-spell-impact-393918.mp3", 0.03, 1.1, -12.0, 0.07),
		Id.SWOOP: _clip(steam, 0.0, 0.32, -13.0, 0.1, 1.9),
		# Dron: su descarga propia y, en la embestida, un whoosh saturado y a baja
		# resolución (tools/build_dron_whoosh.py) muy por debajo del resto
		Id.DRONE_ZAP: _clip("dragon-studio-electric-discharge-386160.mp3", 0.19, 0.6, -11.0, 0.08, 1.2),
		Id.DRONE_WHOOSH: _clip("dron_whoosh_distorsionado.wav", 0.0, 0.0, -34.0, 0.12, 0.85),
		Id.IMPACT: _clip(step, 0.0, 0.0, -3.0, 0.2, 0.6),

		Id.STEP: _clip(step, 0.0, 0.0, -4.0, 0.16, 0.9),
		Id.ROBOT_DEATH: _clip(crash, 0.03, 0.0, -9.0, 0.13),
		Id.ALARM: _clip(ALARM_FILE, 0.0, 0.0, -10.0, 0.02),

		Id.PISTON_SLAM: _clip(crash, 0.03, 0.6, -11.0, 0.08, 0.62),
		Id.STEAM: _clip(steam, 0.0, 1.5, -14.0, 0.1),
		Id.DOOR: _clip(steam, 0.2, 0.45, -16.0, 0.08, 1.5),
		Id.GATE: _clip(steam, 0.0, 0.9, -12.0, 0.06, 0.7),
		Id.PORTAL: _clip(shield, 0.15, 0.7, -14.0, 0.08, 1.2),
		Id.UNLOCK: _clip(shield, 0.15, 1.5, -14.0, 0.03),
		# Nota suelta del arpegio de victoria: ver jingle()
		Id.LEVEL_DONE: _clip(blip, 0.0, 0.16, -13.0, 0.0),
		Id.ACTIVATE: _clip(blip, 0.0, 0.0, -11.0, 0.05, 1.0),
		Id.CHECKPOINT: _clip(blip, 0.0, 0.0, -11.0, 0.03, 1.5),
		Id.SHOCK: _clip(shock, 0.04, 0.6, -19.0, 0.08),

		Id.UI_HOVER: _clip(blip, 0.0, 0.09, -20.0, 0.04, 1.7),
		Id.UI_CLICK: _clip(blip, 0.0, 0.0, -13.0, 0.04, 1.2),
		# Fallo corto de uso general: siete variantes en huecos de 0,5 s (tools/build_glitches.py)
		Id.GLITCH: _clips("glitch_general.wav", [Vector2(0.0, 0.4), Vector2(0.5, 0.2), Vector2(1.0, 0.21), Vector2(1.5, 0.36), Vector2(2.0, 0.36), Vector2(2.5, 0.2), Vector2(3.0, 0.18)], -17.0, 0.18, 1.0),

		Id.CHARGE: _clip(weld, 0.4, 0.0, -9.0, 0.0),
		Id.SLOW_TIME: _clip("freesound_community-031451_galaktisk-time-signalwav-75201.mp3", 10.5, 0.0, -12.0, 0.0),
		Id.LASER_HUM: _clip(weld, 0.4, 0.0, -14.0, 0.0, 0.6),
		# Sirena de fondo mientras dura la alarma: muy baja y más grave que el aviso
		Id.ALARM_LOOP: _clip(ALARM_FILE, 0.0, 0.0, -21.0, 0.0, 0.8),
		# Zumbido mientras se hackea el rótulo del menú (tools/build_glitches.py)
		Id.HACK_LOOP: _clip("menu_hackeo_bucle.wav", 0.0, 0.0, -20.0, 0.0),

	}


## Frases de la voz del virus: fichero, trozos (inicio, duración) y volumen.
## Vienen grabadas a volúmenes muy distintos: cada una lleva la ganancia que la
## deja como el resto de efectos puntuales (pico por debajo de −9 dB).
static func _voice_bank() -> Array:
	return [
		{"file": "kuzu420-beeps-down-281317.mp3", "slices": [Vector2(0.0, 0.52)], "db": 4.0},
		{"file": "kuzu420-err-393448.mp3", "slices": [Vector2(0.22, 0.38)], "db": 5.5},
		{"file": "kuzu420-spinning-head-cartoon-anime-sfx-634980.mp3", "slices": [Vector2(0.38, 0.75), Vector2(0.7, 0.6)], "db": -1.5},
		{"file": "kuzu420-strange-appearing-sfx-648575.mp3", "slices": [Vector2(2.55, 0.75)], "db": 4.0},
		{"file": "kuzu420-supermario-alike-but-weirder-403711.mp3", "slices": [Vector2(0.4, 0.42), Vector2(1.85, 0.3)], "db": -12.0},
	]


# --- Uso ------------------------------------------------------------------------

## Reproduce un efecto. Con [param at] (posición global) suena desde ese punto y
## se atenúa con la distancia; sin él, suena igual en todas partes.
## [param pitch] y [param db] se suman a los del catálogo (p. ej. para que cada
## bala de una ráfaga suba un poco de tono). Devuelve el reproductor, o null.
static func play(context: Node, id: Id, at: Variant = null, pitch: float = 1.0, db: float = 0.0) -> Node:
	var hub := _hub(context)
	if hub == null:
		return null
	var now := Time.get_ticks_msec()
	if now - int(_last_time.get(id, -1000)) < MIN_GAP_MSEC:
		return null
	_last_time[id] = now
	# Lo que hace el propio jugador se oye siempre entero, esté donde esté
	if id in UNPLACED:
		at = null
	var def: Dictionary = _defs[id]
	var stream := hub._stream(def["file"], false)
	if stream == null:
		return null
	var slice := _pick_slice(id, def["slices"])
	var player := _make_player(hub, stream, at)
	player.set("pitch_scale", maxf(def["pitch"] * pitch * _varied(id, def["vary"]) * _slow_motion(), 0.05))
	player.set("volume_db", def["db"] + db + randf_range(-1.0, 0.5))
	player.call("play", slice.x)
	if slice.y > 0.0:
		_cut(player, slice.y / float(player.get("pitch_scale")))
	_limit_voices(id, player)
	return player


## La voz del virus: una frase al azar de [method _voice_bank], remezclada
## distinta cada vez. Nunca repite frase ni tipo de remix dos veces seguidas:
## 0 = entera a otro tono, 1 = tartamudeo del arranque y luego el resto,
## 2 = troceada y barajada, 3 = barrido (trozos cada vez más agudos o graves).
static func voice(context: Node, at: Variant = null) -> void:
	var hub := _hub(context)
	if hub == null:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_time.get(Id.VOICE, -1000)) < VOICE_GAP_MSEC:
		return
	_last_time[Id.VOICE] = now
	var bank := _voice_bank()
	var index := randi() % bank.size()
	if index == _voice_last:
		index = (index + 1 + randi() % (bank.size() - 1)) % bank.size()
	_voice_last = index
	var phrase: Dictionary = bank[index]
	var stream := hub._stream(VOICE_DIR + String(phrase["file"]), false)
	if stream == null:
		return
	var slices: Array = phrase["slices"]
	var slice: Vector2 = slices[randi() % slices.size()]
	var db: float = phrase["db"]
	# Tono base en escala logarítmica, lejos del de la vez anterior
	var base := 1.0
	for attempt in 6:
		base = exp(randf_range(log(VOICE_PITCH_MIN), log(VOICE_PITCH_MAX)))
		if absf(log(base / _voice_pitch)) > 0.2:
			break
	_voice_pitch = base
	var mode := randi() % 4
	if mode == _voice_mode:
		mode = (mode + 1 + randi() % 3) % 4
	_voice_mode = mode
	# Granos: (inicio, duración en el fichero, tono)
	var grains: Array[Vector3] = []
	match mode:
		0:
			grains.append(Vector3(slice.x, slice.y, base))
		1:
			var chip := minf(randf_range(0.05, 0.09), slice.y * 0.4)
			var step := 1.12 if randf() < 0.5 else 0.89
			var count := randi_range(2, 4)
			for i in count:
				grains.append(Vector3(slice.x, chip, base * pow(step, i)))
			grains.append(Vector3(slice.x, slice.y, base * pow(step, count)))
		2:
			var parts := randi_range(3, 4)
			var order: Array = range(parts)
			order.shuffle()
			if order == range(parts):
				order.reverse()
			var part := slice.y / parts
			for i: int in order:
				grains.append(Vector3(slice.x + part * i, part, base * randf_range(0.78, 1.28)))
		_:
			var parts := randi_range(4, 6)
			var part := slice.y / parts
			var bend := 1.14 if randf() < 0.5 else 0.87
			var start := base / pow(bend, (parts - 1) * 0.5)
			for i in parts:
				grains.append(Vector3(slice.x + part * i, part, start * pow(bend, i)))
	_voice_take += 1
	var take := _voice_take
	# Una pulsación nueva corta en seco lo que quedara de la anterior
	for old: Variant in _voices.get(Id.VOICE, []):
		stop(old, 0.03)
	_voices[Id.VOICE] = []
	for i in grains.size():
		var grain := grains[i]
		var pitch := clampf(grain.z, 0.4, 2.6) * _slow_motion()
		var player := _make_player(hub, stream, at)
		player.set("pitch_scale", pitch)
		player.set("volume_db", db + randf_range(-1.0, 0.5))
		player.call("play", grain.x)
		var seconds := grain.y / pitch
		_cut(player, seconds)
		(_voices[Id.VOICE] as Array).append(player)
		if i < grains.size() - 1:
			await hub.get_tree().create_timer(seconds, true, false, true).timeout
			if not is_instance_valid(hub) or take != _voice_take:
				return


## Arpegio corto y ascendente con el efecto [param id]: [param steps] son los
## tonos de cada nota, separadas [param gap] segundos. Para la victoria.
static func jingle(context: Node, id: Id, steps: Array = [1.0, 1.26, 1.5], gap: float = 0.11) -> void:
	var hub := _hub(context)
	if hub == null:
		return
	for i in steps.size():
		if i > 0:
			await hub.get_tree().create_timer(gap, true, false, true).timeout
			if not is_instance_valid(hub):
				return
		_last_time.erase(id) # las notas van seguidas a propósito
		play(hub, id, null, float(steps[i]))


## No deja apilarse más de [constant MAX_VOICES] copias del mismo efecto.
static func _limit_voices(id: int, player: Node) -> void:
	var live: Array = []
	for voice: Variant in _voices.get(id, []):
		if is_instance_valid(voice) and not voice.is_queued_for_deletion():
			live.append(voice)
	live.append(player)
	while live.size() > MAX_VOICES:
		stop(live.pop_front(), 0.04)
	_voices[id] = live


## Arranca un bucle y lo devuelve; se apaga con [method stop]. Con [param follow]
## va pegado a ese nodo y se atenúa con la distancia (y muere con él).
static func loop(context: Node, id: Id, follow: Node2D = null, db: float = 0.0) -> Node:
	var hub := _hub(context)
	if hub == null:
		return null
	var def: Dictionary = _defs[id]
	var stream := hub._stream(def["file"], true)
	if stream == null:
		return null
	var player: Node
	if follow:
		player = _positional(stream)
		follow.add_child(player)
	else:
		player = _make_player(hub, stream, null)
	player.set("pitch_scale", def["pitch"])
	player.set("volume_db", def["db"] + db)
	player.set_meta(&"sfx_loop", true)
	player.call("play", (def["slices"][0] as Vector2).x)
	return player


## Apaga con un fundido un sonido devuelto por [method play] o [method loop].
## [param player] va sin tipo a propósito: puede llegar ya liberado.
static func stop(player: Variant, fade: float = 0.15) -> void:
	if not is_instance_valid(player) or player.is_queued_for_deletion() or player.has_meta(&"sfx_stopping"):
		return
	player.set_meta(&"sfx_stopping", true)
	if not player.is_inside_tree() or fade <= 0.0:
		player.queue_free()
		return
	var tween: Tween = player.create_tween()
	tween.tween_property(player, "volume_db", -60.0, fade)
	tween.tween_callback(player.queue_free)


## Cambia el tono de un bucle (p. ej. una carga que sube): 1 = el del catálogo.
static func set_pitch(player: Variant, id: Id, pitch: float) -> void:
	if is_instance_valid(player) and not _defs.is_empty():
		player.set("pitch_scale", maxf(float(_defs[id]["pitch"]) * pitch, 0.05))


# --- Interior -----------------------------------------------------------------

static func _hub(context: Node) -> Sfx:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return null
	var root := context.get_tree().root
	var hub := root.get_node_or_null(HUB_NAME) as Sfx
	if hub == null:
		# Lo normal es que ya exista: es el autoload SfxHub de project.godot
		hub = Sfx.new()
		hub.name = HUB_NAME
		# Cuelga de la raíz: la música no se corta al cambiar de escena. Se añade
		# en diferido porque la raíz está ocupada mientras carga la escena
		root.add_child.call_deferred(hub)
	# Recién creado aún no está en el árbol: ese primer sonido se pierde
	return hub if hub.is_inside_tree() else null


func _stream(file: String, looped: bool) -> AudioStream:
	var key := file + ("#loop" if looped else "")
	if _streams.has(key):
		return _streams[key]
	var stream: AudioStream = null
	# Un nombre suelto se busca en DIR; una ruta res:// completa se usa tal cual
	var path := file if file.begins_with("res://") else DIR + file
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
	if stream == null:
		push_warning("Sfx: falta el sonido %s" % file)
	elif looped:
		# Copia propia: activar el bucle en el recurso compartido lo cambiaría para todos
		stream = stream.duplicate()
		var wav := stream as AudioStreamWAV
		if wav:
			# Un WAV no tiene «loop»: se le marca el bucle de principio a fin
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(wav.get_length() * wav.mix_rate)
		else:
			stream.set("loop", true)
	_streams[key] = stream
	return stream


static func _make_player(hub: Sfx, stream: AudioStream, at: Variant) -> Node:
	var player: Node
	if at is Vector2:
		var spatial := _positional(stream)
		spatial.position = at # el hub no es un CanvasItem: es posición global
		player = spatial
	else:
		var flat := AudioStreamPlayer.new()
		flat.stream = stream
		flat.bus = BUS_SFX
		player = flat
	player.connect(&"finished", player.queue_free)
	hub.add_child(player)
	return player


static func _positional(stream: AudioStream) -> AudioStreamPlayer2D:
	var player := AudioStreamPlayer2D.new()
	player.stream = stream
	player.bus = BUS_SFX
	player.max_distance = HEARING_DISTANCE
	player.attenuation = 1.6
	player.panning_strength = 0.7
	return player


## Tono al azar alrededor de 1 que no repite (ni casi) el de la vez anterior.
static func _varied(id: int, vary: float) -> float:
	if vary <= 0.0:
		return 1.0
	var last: float = _last_pitch.get(id, 1.0)
	var pitch := 1.0
	for attempt in 4:
		pitch = 1.0 + randf_range(-vary, vary)
		if absf(pitch - last) > vary * 0.35:
			break
	_last_pitch[id] = pitch
	return pitch


static func _pick_slice(id: int, slices: Array) -> Vector2:
	if slices.size() == 1:
		return slices[0]
	var index := randi() % slices.size()
	if index == int(_last_slice.get(id, -1)):
		index = (index + 1) % slices.size()
	_last_slice[id] = index
	return slices[index]


static func _slow_motion() -> float:
	return lerpf(1.0, clampf(Engine.time_scale, 0.1, 1.0), SLOW_MOTION_PITCH)


## Corta el sonido a los [param seconds] con un fundido corto (para usar solo un trozo).
static func _cut(player: Node, seconds: float) -> void:
	var fade := minf(0.08, seconds * 0.4)
	var tween := player.create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_interval(maxf(seconds - fade, 0.01))
	tween.tween_property(player, "volume_db", -50.0, fade)
	tween.tween_callback(player.queue_free)


func _setup_buses() -> void:
	for bus_name: StringName in [BUS_SFX, BUS_MUSIC]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, &"Master")
	var sfx := AudioServer.get_bus_index(BUS_SFX)
	if AudioServer.get_bus_effect_count(sfx) == 0:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = SFX_CEILING_DB
		AudioServer.add_bus_effect(sfx, limiter)
	var music := AudioServer.get_bus_index(BUS_MUSIC)
	if AudioServer.get_bus_effect_count(music) == 0:
		_music_filter = AudioEffectLowPassFilter.new()
		_music_filter.cutoff_hz = MUSIC_CALM_HZ
		AudioServer.add_bus_effect(music, _music_filter)
	else:
		_music_filter = AudioServer.get_bus_effect(music, 0) as AudioEffectLowPassFilter


func _init() -> void:
	if _defs.is_empty():
		_defs = _catalog()
	_setup_buses()


func _ready() -> void:
	# La música y la interfaz siguen sonando con el juego en pausa
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Volúmenes y pantalla guardados por el jugador, ya con los buses creados
	GameSettings.apply()
	# El cursor del juego (diana, mano o flecha) vive toda la partida
	GameCursor.ensure(self)
	ScreenFX.ensure(self)
	get_tree().node_added.connect(_on_node_added)
	for button in get_tree().root.find_children("*", "BaseButton", true, false):
		_wire_button(button as BaseButton)


func _process(delta: float) -> void:
	_update_music(delta)


# --- Interfaz: cualquier botón suena, sin tocar los menús ----------------------------

func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		_wire_button(node)


func _wire_button(button: BaseButton) -> void:
	if button.has_meta(&"sfx_wired"):
		return
	button.set_meta(&"sfx_wired", true)
	button.pressed.connect(_on_button.bind(Id.UI_CLICK, button))
	button.mouse_entered.connect(_on_button.bind(Id.UI_HOVER, button))
	button.focus_entered.connect(_on_button.bind(Id.UI_HOVER, button))


func _on_button(id: Id, button: BaseButton) -> void:
	if is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled:
		Sfx.play(self, id)


# --- Música ----------------------------------------------------------------------

## Cada escena tiene su tema (menú, lobby y uno por nivel). Con la alarma no
## cambia de canción: la que suena sube de volumen y se abre, y por debajo
## entra una sirena muy baja.
func _update_music(delta: float) -> void:
	var scene := get_tree().current_scene
	var wanted := _music_for(scene)
	if wanted != _music_file:
		_music_file = wanted
		if is_instance_valid(_music):
			Sfx.stop(_music, MUSIC_FADE)
		_music = _music_player(wanted)
	var director := get_tree().get_first_node_in_group(AlertDirector.GROUP) as AlertDirector
	var combat := director != null and director.mode == AlertDirector.Mode.COMBAT
	var in_level := scene != null and wanted in MUSIC_LEVELS
	_music_heat = move_toward(_music_heat, 1.0 if combat else 0.0, delta / MUSIC_FADE)
	_music_open = move_toward(_music_open, 0.0 if in_level and not combat else 1.0, delta / MUSIC_FADE)

	if is_instance_valid(_music) and not _music.has_meta(&"sfx_stopping"):
		var target := lerpf(MUSIC_CALM_DB, MUSIC_COMBAT_DB, _music_heat)
		_music.volume_db = move_toward(_music.volume_db, target, delta * 60.0 / MUSIC_FADE)
	if combat and not is_instance_valid(_siren):
		_siren = Sfx.loop(self, Id.ALARM_LOOP)
	elif not combat and is_instance_valid(_siren):
		Sfx.stop(_siren, MUSIC_FADE)
		_siren = null
	if _music_filter:
		# En escala logarítmica: así el filtro se abre de forma uniforme al oído
		_music_filter.cutoff_hz = MUSIC_CALM_HZ * pow(MUSIC_OPEN_HZ / MUSIC_CALM_HZ, _music_open)


## Tema que le toca a [param scene]: menú, lobby o el del nivel según su puesto.
func _music_for(scene: Node) -> String:
	if scene == null:
		return _music_file
	if scene.is_in_group(&"lobby"):
		return MUSIC_LOBBY
	if scene.is_in_group(&"main_menu") or get_tree().get_first_node_in_group(&"player") == null:
		return MUSIC_MENU
	var sequence := LevelSequence.load_default()
	var index := sequence.index_of(scene.scene_file_path) if sequence else -1
	return MUSIC_LEVELS[maxi(index, 0) % MUSIC_LEVELS.size()]


## Reproductor en bucle de un tema, arrancado en silencio (lo sube _update_music).
func _music_player(file: String) -> AudioStreamPlayer:
	if file.is_empty() or not ResourceLoader.exists(MUSIC_DIR + file):
		return null
	var stream := (load(MUSIC_DIR + file) as AudioStream).duplicate() as AudioStream
	stream.set("loop", true)
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = BUS_MUSIC
	player.volume_db = -60.0
	add_child(player)
	player.play()
	return player
