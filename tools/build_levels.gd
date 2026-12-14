extends SceneTree
## Genera las escenas de nivel a partir de los mapas de texto de tools/levels/.
##
## Uso (con el editor cerrado o sin esas escenas abiertas):
##   godot --headless --path . --script tools/build_levels.gd
##
## Cada mapa es una rejilla de caracteres; ver LEYENDA más abajo. Las líneas que
## empiezan por "# clave: valor" son datos del nivel (name y las cabeceras de más abajo).
## El orden de los niveles NO se decide aquí sino en Niveles/secuencia_niveles.tres.
##
## LEYENDA
##   #  pared / suelo macizo          .  aire
##   =  plataforma atravesable        ^  pinchos        |  rayo láser vertical
##   L  lámpara de techo (decorado, ocupa 2x2)
##   P  jugador    X  terminal de salida    1 2  pareja de portales
##   N  terminal de nivel (lobby): la 1.ª que aparece lleva al 1.er nivel de la secuencia, etc.
##   n  nodo de la red    s  punto de guardado
##   z  sello: compuerta que se abre al activar todos los nodos
##   a e f g h  compuertas (las celdas contiguas forman una sola)
##   A E F G H  interruptor de la compuerta con la misma letra
##
## CABECERAS OPCIONALES
##   # lobby: true                    es el lobby: sin arranque en quieto ni pantalla de resultado
##   # unlock: nodes                  la terminal se abre con los nodos, no eliminando enemigos
##   # switch A: role ASALTO          modo del interruptor A (role <PAPEL> | role | shot | touch);
##                                    "role" sin papel = vale cualquier cuerpo poseído
##   # antivirus: Robocop1, Torreta1  enemigos que no se pueden poseer mientras quede vivo
##                                    alguno sin antivirus (nombres que les da el generador)
##   R  robot láser (mira a la derecha)     r  robot láser (mira a la izquierda)
##   C  robocop    T  torreta (mira a la derecha)
##   D  dron eléctrico    B  dron grande

const LEVELS_DIR := "res://tools/levels"
const OUTPUT_DIR := "res://Niveles"
const TILESET_PATH := "res://Niveles/tileset_niveles.tres"
## Nivel del que se toma el TileSet la primera vez (se guarda como recurso compartido).
const TILESET_DONOR := "res://Niveles/Nivelprueba.tscn"

const TILE := 16
## Fuente del atlas Art/Tileset2/tileset.png dentro del TileSet.
const SRC := 8

# --- Tiles del atlas -----------------------------------------------------------
const FILL := Vector2i(1, 0)            # relleno de muro, sin borde
const CEILING := Vector2i(1, 1)
const FLOOR := Vector2i(1, 3)
const WALL_LEFT := Vector2i(0, 2)       # pared con el interior a su derecha
const WALL_RIGHT := Vector2i(2, 2)      # pared con el interior a su izquierda
# Esquinas cóncavas: el interior queda en diagonal
const INNER := {"se": Vector2i(0, 1), "sw": Vector2i(2, 1), "ne": Vector2i(0, 3), "nw": Vector2i(2, 3)}
# Esquinas convexas de un bloque que sobresale
const OUTER := {"top_left": Vector2i(3, 1), "top_right": Vector2i(4, 1), "bottom_left": Vector2i(3, 2), "bottom_right": Vector2i(4, 2)}
const BLOCK := Vector2i(9, 1)           # bloque suelto (aire a ambos lados)
const PLATFORM_LEFT := Vector2i(0, 7)
const PLATFORM_MID := Vector2i(1, 7)
const PLATFORM_RIGHT := Vector2i(5, 7)
const SPIKES: Array[Vector2i] = [Vector2i(14, 3), Vector2i(15, 3), Vector2i(16, 3), Vector2i(17, 3)]
const LASER_TOP := Vector2i(14, 5)
const LASER_MID := Vector2i(14, 6)
const LASER_BOTTOM := Vector2i(14, 7)
const LAMP := Vector2i(12, 1)           # 2x2
const BACKGROUND := Vector2i(0, 4)      # panel de fondo 2x2
const DECOR: Array[Vector2i] = [Vector2i(2, 4), Vector2i(2, 5)]

const SCENES := {
	"P": "res://Scenes/Prota.tscn",
	"R": "res://Scenes/goofyahrobot.tscn",
	"r": "res://Scenes/goofyahrobot.tscn",
	"C": "res://robocop.tscn",
	"T": "res://Scenes/TurretEnemy.tscn",
	"D": "res://Scenes/drongoofy.tscn",
	"B": "res://Scenes/big_dron.tscn",
	"X": "res://Scenes/exit_terminal.tscn",
}
const DOOR_CHARS := "aefghz"
const SWITCH_CHARS := "AEFGH"
const LEVEL_SCRIPTS := {
	"door": "res://Scripts/level/level_door.gd",
	"switch": "res://Scripts/level/level_switch.gd",
	"node": "res://Scripts/level/hack_node.gd",
	"checkpoint": "res://Scripts/level/checkpoint.gd",
}
const NAMES := {"P": "Prota", "R": "RobotLaser", "r": "RobotLaser", "C": "Robocop", "T": "Torreta", "D": "DronElectrico", "B": "DronGrande", "X": "TerminalSalida"}

var _rows: PackedStringArray
var _width: int
var _height: int


func _init() -> void:
	var tile_set := _shared_tileset()
	var dir := DirAccess.open(LEVELS_DIR)
	var files := Array(dir.get_files()).filter(func(f: String) -> bool: return f.ends_with(".txt"))
	files.sort()
	var built: Array[String] = []
	for file: String in files:
		_build(LEVELS_DIR.path_join(file), tile_set)
		built.append(OUTPUT_DIR.path_join(file.get_basename() + ".tscn"))
	_create_sequence_if_missing(built)
	quit()


## La lista de niveles solo se crea si no existe: a partir de ahí manda lo que
## se edite a mano en el inspector y regenerar los niveles no la pisa.
func _create_sequence_if_missing(levels: Array[String]) -> void:
	if ResourceLoader.exists(LevelSequence.DEFAULT_PATH):
		return
	var sequence := LevelSequence.new()
	sequence.levels = levels
	ResourceSaver.save(sequence, LevelSequence.DEFAULT_PATH)
	print("Secuencia de niveles creada en ", LevelSequence.DEFAULT_PATH)


## El TileSet de los niveles nuevos es un recurso compartido; se extrae una vez del nivel de pruebas.
func _shared_tileset() -> TileSet:
	if not ResourceLoader.exists(TILESET_PATH):
		var donor: Node = load(TILESET_DONOR).instantiate()
		var layer := donor.find_children("*", "TileMapLayer", true, false)[0] as TileMapLayer
		ResourceSaver.save(layer.tile_set, TILESET_PATH)
		donor.free()
		print("TileSet compartido creado en ", TILESET_PATH)
	return load(TILESET_PATH)


func _build(map_path: String, tile_set: TileSet) -> void:
	var meta := {}
	var rows: Array[String] = []
	for line in FileAccess.get_file_as_string(map_path).split("\n"):
		if line.begins_with("# "):
			var parts := line.substr(2).split(":", true, 1)
			if parts.size() == 2:
				meta[parts[0].strip_edges()] = parts[1].strip_edges()
		elif not line.strip_edges().is_empty():
			rows.append(line)
	_rows = PackedStringArray(rows)
	_height = rows.size()
	_width = rows[0].length()
	for row in rows:
		if row.length() != _width:
			push_error("%s: todas las filas deben medir %d caracteres" % [map_path, _width])
			return

	var level_name := map_path.get_file().get_basename()
	var level_root := Node2D.new()
	level_root.name = String(meta.get("name", level_name)).to_pascal_case()

	var background := _add_layer(level_root, "Fondo", tile_set, -3)
	var ground := _add_layer(level_root, "Suelo", tile_set, -2)
	_paint(background, ground)

	_add_scripted(level_root, "Node", "FlyingGraph", "res://Scripts/flyingGraph.gd").set("tilemap", ground)
	_add_scripted(level_root, "Node", "LevelLighting", "res://Scripts/VFX/level_lighting.gd")
	var motes := _add_scripted(level_root, "CPUParticles2D", "AmbientParticles", "res://Scripts/VFX/environment_particles.gd")
	motes.set("follow_camera", true)
	var camera := _add_scripted(level_root, "Camera2D", "Camera", "res://Scripts/level_camera.gd") as Camera2D
	camera.zoom = Vector2(2.4, 2.4)
	camera.set("level_bounds", Rect2(0, 0, _width * TILE, _height * TILE))

	_spawn_entities(level_root, meta)
	if String(meta.get("lobby", "")) == "true":
		level_root.add_to_group("lobby", true)

	var packed := PackedScene.new()
	packed.pack(level_root)
	var out := OUTPUT_DIR.path_join(level_name + ".tscn")
	var error := ResourceSaver.save(packed, out)
	print("%s -> %s (%dx%d) %s" % [map_path.get_file(), out, _width, _height, "OK" if error == OK else "ERROR %d" % error])
	level_root.free()


func _add_layer(level_root: Node, layer_name: String, tile_set: TileSet, z: int) -> TileMapLayer:
	var layer := TileMapLayer.new()
	layer.name = layer_name
	layer.tile_set = tile_set
	layer.z_index = z
	level_root.add_child(layer)
	layer.owner = level_root
	return layer


func _add_scripted(level_root: Node, type: String, node_name: String, script_path: String) -> Node:
	var node: Node = ClassDB.instantiate(type)
	node.name = node_name
	node.set_script(load(script_path))
	level_root.add_child(node)
	node.owner = level_root
	return node


# --- Tiles ---------------------------------------------------------------------

func _at(x: int, y: int) -> String:
	if x < 0 or y < 0 or x >= _width or y >= _height:
		return "#"
	return _rows[y][x]


func _solid(x: int, y: int) -> bool:
	return _at(x, y) == "#"


func _paint(background: TileMapLayer, ground: TileMapLayer) -> void:
	for y in _height:
		for x in _width:
			var cell := Vector2i(x, y)
			var ch := _at(x, y)
			if ch == "#":
				ground.set_cell(cell, SRC, _wall_tile(x, y))
				continue

			# Fondo en todo el interior, con algún detalle suelto (determinista)
			var back := BACKGROUND + Vector2i(x % 2, y % 2)
			if (x * 7 + y * 13) % 47 == 0:
				back = DECOR[(x + y) % DECOR.size()]
			background.set_cell(cell, SRC, back)

			match ch:
				"=":
					var left := _at(x - 1, y) == "="
					var right := _at(x + 1, y) == "="
					var tile := PLATFORM_MID
					if not left and right:
						tile = PLATFORM_LEFT
					elif left and not right:
						tile = PLATFORM_RIGHT
					ground.set_cell(cell, SRC, tile)
				"^":
					ground.set_cell(cell, SRC, SPIKES[(x * 3 + y) % SPIKES.size()])
				"|":
					var tile := LASER_MID
					if _at(x, y - 1) != "|":
						tile = LASER_TOP
					elif _at(x, y + 1) != "|":
						tile = LASER_BOTTOM
					ground.set_cell(cell, SRC, tile)
				"L":
					for dx in 2:
						for dy in 2:
							ground.set_cell(cell + Vector2i(dx, dy), SRC, LAMP + Vector2i(dx, dy))


## Elige el tile de un bloque macizo según por dónde le queda el aire.
func _wall_tile(x: int, y: int) -> Vector2i:
	var up := not _solid(x, y - 1)
	var down := not _solid(x, y + 1)
	var left := not _solid(x - 1, y)
	var right := not _solid(x + 1, y)

	if (up and down) or (left and right):
		return BLOCK
	if up and left:
		return OUTER["top_left"]
	if up and right:
		return OUTER["top_right"]
	if down and left:
		return OUTER["bottom_left"]
	if down and right:
		return OUTER["bottom_right"]
	if up:
		return FLOOR
	if down:
		return CEILING
	if right:
		return WALL_LEFT
	if left:
		return WALL_RIGHT
	# Sin aire en los lados: mira las diagonales para las esquinas interiores
	if not _solid(x + 1, y + 1):
		return INNER["se"]
	if not _solid(x - 1, y + 1):
		return INNER["sw"]
	if not _solid(x + 1, y - 1):
		return INNER["ne"]
	if not _solid(x - 1, y - 1):
		return INNER["nw"]
	return FILL


# --- Entidades -----------------------------------------------------------------

func _spawn_entities(level_root: Node, meta: Dictionary) -> void:
	var portals := {}
	var counters := {}
	var antivirus: Array[String] = []
	for entry in String(meta.get("antivirus", "")).split(",", false):
		antivirus.append(entry.strip_edges())
	# El jugador primero: así queda arriba en el árbol de la escena
	for pass_char in ["P", ""]:
		for y in _height:
			for x in _width:
				var ch := _at(x, y)
				if (pass_char == "P") != (ch == "P"):
					continue
				var center := Vector2(x * TILE + TILE * 0.5, y * TILE + TILE * 0.5)
				if SCENES.has(ch):
					var node: Node2D = load(SCENES[ch]).instantiate()
					counters[ch.to_upper()] = counters.get(ch.to_upper(), 0) + 1
					var count: int = counters[ch.to_upper()]
					node.name = NAMES[ch] if count == 1 and ch in ["P", "X"] else "%s%d" % [NAMES[ch], count]
					node.position = center
					if ch == "X":
						# El origen de la terminal está en su base: se apoya en el suelo
						node.position.y = (y + 1) * TILE
						node.set("enemies_allowed", int(meta.get("enemies_allowed", "0")))
						if String(meta.get("unlock", "")) == "nodes":
							node.set("unlock_mode", 1) # ExitTerminal.UnlockMode.NODES
					elif node.name in antivirus:
						node.add_to_group("antivirus", true)
					elif ch == "r":
						node.set("facing_right", false)
					level_root.add_child(node)
					node.owner = level_root
				elif ch == "1" or ch == "2":
					portals[ch] = _make_portal(level_root, "Portal" + ("A" if ch == "1" else "B"), center)
				elif ch == "N":
					var index: int = counters.get("N", 0)
					counters["N"] = index + 1
					var level_terminal: Node2D = load(SCENES["X"]).instantiate()
					level_terminal.set_script(load("res://Scripts/level/level_terminal.gd"))
					level_terminal.set("level_index", index)
					level_terminal.name = "TerminalNivel%d" % (index + 1)
					level_terminal.position = Vector2(center.x, (y + 1) * TILE)
					level_root.add_child(level_terminal)
					level_terminal.owner = level_root
				elif ch == "n":
					counters["n"] = counters.get("n", 0) + 1
					var hack := _add_scripted(level_root, "Area2D", "Nodo%d" % counters["n"], LEVEL_SCRIPTS["node"]) as Node2D
					hack.position = center
				elif ch == "s":
					counters["s"] = counters.get("s", 0) + 1
					var save := _add_scripted(level_root, "Area2D", "PuntoGuardado%d" % counters["s"], LEVEL_SCRIPTS["checkpoint"]) as Node2D
					save.position = Vector2(center.x, (y + 1) * TILE)

	if portals.has("1") and portals.has("2"):
		portals["1"].set("destination", portals["2"])
		portals["2"].set("destination", portals["1"])

	_spawn_doors_and_switches(level_root, meta)


## Compuertas (cada grupo de celdas contiguas con la misma letra es una) y sus interruptores.
func _spawn_doors_and_switches(level_root: Node, meta: Dictionary) -> void:
	var doors := {} # letra -> nombres de las compuertas con esa letra
	var visited := {}
	for y in _height:
		for x in _width:
			var ch := _at(x, y)
			if not DOOR_CHARS.contains(ch) or visited.has(Vector2i(x, y)):
				continue
			# Rectángulo que ocupan las celdas contiguas de esta letra
			var area := Rect2i(x, y, 1, 1)
			var pending: Array[Vector2i] = [Vector2i(x, y)]
			while not pending.is_empty():
				var cell: Vector2i = pending.pop_back()
				if visited.has(cell) or _at(cell.x, cell.y) != ch:
					continue
				visited[cell] = true
				area = area.merge(Rect2i(cell, Vector2i.ONE))
				for step in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
					pending.append(cell + step)

			var names: Array = doors.get(ch, [])
			var door_name := "Sello" if ch == "z" else "Compuerta_%s" % ch
			if not names.is_empty():
				door_name += str(names.size() + 1)
			var door := _add_scripted(level_root, "StaticBody2D", door_name, LEVEL_SCRIPTS["door"]) as Node2D
			door.position = (Vector2(area.position) + Vector2(area.size) * 0.5) * TILE
			door.set("size", Vector2(area.size) * TILE)
			door.set("opens_with_all_nodes", ch == "z")
			names.append(door_name)
			doors[ch] = names

	for y in _height:
		for x in _width:
			var ch := _at(x, y)
			if not SWITCH_CHARS.contains(ch):
				continue
			var switch := _add_scripted(level_root, "Area2D", "Interruptor_%s" % ch, LEVEL_SCRIPTS["switch"]) as Node2D
			# Formato de la cabecera: "role <PAPEL>", "shot" o "touch" (por defecto)
			var spec := String(meta.get("switch %s" % ch, "touch")).split(" ", false)
			var mode: int = {"role": 0, "shot": 1, "touch": 2}.get(spec[0], 2)
			switch.set("mode", mode)
			if mode == 0 and spec.size() > 1:
				switch.set("required_role", spec[1])
			# La placa (role) va a ras de suelo; la diana y la palanca, centradas en su celda
			var switch_y := (y + 1.0) * TILE if mode == 0 else (y + 0.5) * TILE
			switch.position = Vector2(x * TILE + TILE * 0.5, switch_y)
			var paths: Array[NodePath] = []
			for door_name: String in doors.get(ch.to_lower(), []):
				paths.append(NodePath("../" + door_name))
			switch.set("doors", paths)


func _make_portal(level_root: Node, portal_name: String, center: Vector2) -> Area2D:
	var portal := Area2D.new()
	portal.name = portal_name
	portal.position = center
	portal.collision_mask = 2 # PlayerBody
	portal.set_script(load("res://Scripts/ScriptsComponents/portal.gd"))
	level_root.add_child(portal)
	portal.owner = level_root

	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(14, 22)
	shape.shape = rect
	portal.add_child(shape)
	shape.owner = level_root

	# Óvalo translúcido para que el portal se vea aunque no haya tile debajo
	var oval := Polygon2D.new()
	oval.name = "Ovalo"
	var points := PackedVector2Array()
	for i in 16:
		var angle := TAU * i / 16.0
		points.append(Vector2(cos(angle) * 6.0, sin(angle) * 11.0))
	oval.polygon = points
	oval.color = Color(0.75, 0.5, 1.0, 0.55)
	portal.add_child(oval)
	oval.owner = level_root
	return portal
