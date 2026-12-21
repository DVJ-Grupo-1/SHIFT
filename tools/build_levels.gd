extends SceneTree
## Genera las escenas de nivel a partir de los mapas de texto de tools/levels/.
##
## Uso (con el editor cerrado o sin esas escenas abiertas):
##   godot --headless --path . --script tools/build_levels.gd
##   godot --headless --path . --script tools/build_levels.gd -- lobby 07_el_nucleo
## Sin nombres regenera todos los mapas; con nombres, solo esos (así no se pisa
## un nivel generado que luego se haya retocado a mano en el editor).
##
## Cada mapa es una rejilla de caracteres; ver LEYENDA más abajo. Las líneas que
## empiezan por "# clave: valor" son datos del nivel (name y las cabeceras de más abajo).
## El orden de los niveles NO se decide aquí sino en levels/secuencia_niveles.tres.
##
## LEYENDA
##   #  pared / suelo macizo          .  aire
##   =  plataforma atravesable        ^  púas electrificadas (cortafuegos)
##   w  pinchos sin corriente: al virus suelto no le hacen nada; al cuerpo que posee, sí
##   > <  cinta transportadora (empuja hacia ese lado)    _  cinta averiada: parada y con chispas
##   |  rayo láser vertical (fijo)
##   !  barrera láser intermitente vertical: la celda marca su extremo de arriba; ocupa 1x3
##   ~  barrera láser intermitente tumbada: la celda marca su extremo izquierdo; ocupa 3x1
##      (! y ~ se escriben en sus 3 celdas; un tramo de 6 son dos barreras a la vez, y cada
##      tramo nuevo se enciende a destiempo del anterior)
##   L  lámpara de techo (decorado, ocupa 2x2)
##   P  jugador    X  terminal de salida    1 2  pareja de enchufes (el virus viaja de uno a otro);
##      con más (1 a 9) forman un anillo que se recorre en orden. En el lobby no expulsan nunca
##   N  terminal de nivel (lobby): se numeran de abajo arriba y de izquierda a derecha;
##      la 1.ª lleva al 1.er nivel de la secuencia, etc.
##   x  terminal de adorno (lobby): apagada o, una de cada dos, rota. No lleva a ningún nivel
##   n  nodo de la red    s  punto de guardado
##   z  sello: compuerta que se abre al activar todos los nodos
##   a e f g h  compuertas (las celdas contiguas forman una sola)
##   A E F H    interruptor de la compuerta con la misma letra (la G no: es un robocop)
##
## CABECERAS OPCIONALES
##   # lobby: true                    es el lobby: sin arranque en quieto ni pantalla de resultado
##   # unlock: nodes                  la terminal se abre con los nodos, no eliminando enemigos
##   # switch A: role ASALTO          modo del interruptor A (role <PAPEL> | role | shot | touch);
##                                    "role" sin papel = vale cualquier cuerpo poseído
##   # antivirus: Robocop1, Torreta1  enemigos que no se pueden poseer mientras quede vivo
##                                    alguno sin antivirus (nombres que les da el generador)
##   # theme: exterior                nivel al aire libre: cielo de fondo, siluetas de
##                                    edificios y bloques del tileset industrial
##   # zones: 20:base, 40:fabrica, 99:tech
##                                    mezcla de tilesets por columnas: hasta la columna 20
##                                    estilo base, hasta la 40 fabrica, etc.
##                                    Estilos: base | tech | fabrica | exterior | rp2 | rp1
##   # regions: 0,0,42,13:rp1         un rectángulo de celdas (x0,y0,x1,y1, contando desde la
##                                    primera fila del mapa) con otro estilo que el de su zona;
##                                    varios, separados por ";"
##   # sign 12,5: TEXTO               cartel flotante centrado en la celda (columna, fila)
##   # piston_damage: 0               daño de los pistones del mapa (0 = solo chafan)
##   # terminals: 6,37 13,37 ...      orden explícito de las terminales de nivel (columna,fila
##                                    del mapa, contando desde 0), si no vale ninguna regla
##   # terminal_order: columns        las terminales de nivel (N) se numeran de izquierda a
##                                    derecha (y de abajo arriba en la misma columna), en vez
##                                    de piso a piso
##   # broken_sockets: 2,3            enchufes que nacen averiados: se arreglan (para siempre)
##                                    al tocarlos con el salto, y entonces entran en la red
##   # zoom: 2.0                      zoom de la cámara (2.4 si no se dice)
##   # darkness: 0.3                  0 = nivel a oscuras, 1 = sin oscuridad
##
## MÁS PIEZAS
##   v  pistón aplastador: la celda marca su esquina superior izquierda; ocupa 2x4
##      y cuelga del techo que tenga encima. Varias v seguidas caen escalonadas.
##   d  puerta automática: la celda marca su esquina superior izquierda; ocupa 2x4
##   >  <  cinta transportadora hacia la derecha / izquierda (es suelo macizo)
##
##   R  robot láser (mira a la derecha)     r  robot láser (mira a la izquierda)
##   C  robocop    T  torreta (mira a la derecha)    t  torreta que mira a la izquierda
##   G  robocop de guardia: no salta ni se sale de su plataforma
##   D  dron eléctrico    B  dron grande

const LEVELS_DIR := "res://tools/levels"
const OUTPUT_DIR := "res://levels"
const TILESET_PATH := "res://levels/tileset_niveles.tres"
## Nivel del que se toma el TileSet la primera vez (se guarda como recurso compartido).
const TILESET_DONOR := "res://levels/02_paciente_cero.tscn"

const TILE := 16
## Fuente del atlas art/tilesets/main/tileset.png dentro del TileSet.
const SRC := 8

# --- Tiles del atlas -----------------------------------------------------------
const FILL := Vector2i(1, 0)            # relleno de muro, sin borde (con rejilla)
const FILL_PLAIN := Vector2i(0, 0)      # relleno de muro liso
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

# --- Otros estilos ---------------------------------------------------------------
const SRC_TECH := 1       # art/tilesets/industrial/1_Industrial_Tileset_1B.png (rojo y azul)
const SRC_SILHOUETTE := 4 # art/tilesets/industrial/2_Industrial_Tileset_1B_Background.png (siluetas azules)
const SRC_ORANGE := 13    # art/tilesets/main/plataforma_naranja.png: versión fábrica (naranja) de las plataformas finas
const SRC_FACTORY := 9    # art/tilesets/objects/spritesheet (1).png (paneles y franjas de aviso)
const SKY_TEXTURE := "res://art/tilesets/industrial/3_Far_Background_Tile.png"
# Piezas de los bloques de la fábrica (ver _factory_tile)
const FACTORY_STRIPES := 0
const FACTORY_PANEL := 1
const FACTORY_BEAM := 2
const FACTORY_STRIPES_TILE := Vector2i(10, 2)   # franjas de aviso, 2x2
const FACTORY_BEAM_TILE := Vector2i(8, 8)       # viga, 2x1
const FACTORY_CRATE := Vector2i(0, 13)          # caja pequeña, 1x1 (dos modelos, uno bajo otro)
# Paneles de 2x2: liso con remaches, liso ancho, con marco, y con escuadra
const FACTORY_PANELS: Array[Vector2i] = [Vector2i(2, 0), Vector2i(8, 4), Vector2i(6, 13), Vector2i(10, 15), Vector2i(0, 0)]
# [tope del sorteo sobre 100, índice en FACTORY_PANELS]
const FACTORY_PANEL_ODDS := [[46, 0], [70, 1], [84, 2], [94, 3], [100, 4]]
const CONVEYOR_BELT := Vector2i(0, 2)     # tramo de cinta
const CONVEYOR_END := Vector2i(1, 2)      # remate derecho (el izquierdo, volteado)
const SRC_RP2 := 12       # art/tilesets/rp2/TileSet_RP2 (16x16).png (marcos verdes y paneles azul marino)
# Piezas del RP2 (ver _rp2_tile). El marco verde es una pieza de 9x5 que se usa
# como un nueve-partes: esquinas, cantos e interior oscuro
const RP2_FILL := Vector2i(7, 3)                # interior oscuro del marco
const RP2_PANEL := Vector2i(15, 3)              # panel azul de 2x2
const RP2_PANEL_DIM := Vector2i(15, 5)          # el mismo panel, apagado
const RP2_ORB := Vector2i(5, 2)                 # esfera verde de 2x2
const RP2_SLAB := Vector2i(4, 7)                # losa de 1 de grosor: izquierda, centro, derecha
const RP2_GEM := Vector2i(8, 7)                 # bloque suelto
const RP2_PILLAR := Vector2i(12, 1)             # tabique de 1 de ancho: arriba, centro, abajo
const RP2_PLATFORM := Vector2i(1, 7)            # plataforma fina: izquierda, centro, derecha
# Fondo: pilares de 3x5 que se repiten de arriba abajo y, entre ellos, tubos y depósitos
const RP2_BG_PILLAR := Vector2i(7, 22)          # 3x5
const RP2_BG_PIPE := Vector2i(11, 22)           # 6x1
const RP2_BG_TANK := Vector2i(11, 28)           # 6x3
const RP2_BG_PERIOD := 9                        # 3 de pilar y 6 de hueco
const SRC_RP1 := 11       # art/tilesets/rp1/TileSet_RP1_Free (16x16).png (marcos naranjas y azules)
# Piezas del RP1 (ver _rp1_tile). El marco naranja es una pieza de 9x4 (columnas
# 8 a 16, filas 5 a 8): esquinas, cantos de arriba y de abajo y dos cantos laterales
const RP1_FILL := Vector2i(12, 6)               # interior oscuro del marco
const RP1_ORB := Vector2i(4, 1)                 # cara naranja de 2x2
const RP1_LENS := Vector2i(14, 1)               # lente azul y naranja de 2x2
const RP1_SLAB := Vector2i(1, 5)                # losa de 1 de grosor: izquierda, centro, derecha
const RP1_GEM := Vector2i(5, 5)                 # bloque suelto
const RP1_PILLAR := Vector2i(7, 1)              # tabique de 1 de ancho (dos modelos): arriba, centro, abajo
const RP1_PLATFORM := Vector2i(1, 7)            # plataforma fina: izquierda, centro, derecha
# Fondo: chapas oscuras remachadas de 5x3 (dos modelos) y columnas finas de 2 de ancho
const RP1_BG_PLATE := Vector2i(21, 28)
const RP1_BG_PILLAR := Vector2i(5, 27)          # 2x7: capitel (2), collar, fuste (2), basa (2)
const RP1_BG_PERIOD := 12                       # 2 de columna y 10 de chapas
const STYLES := ["base", "tech", "fabrica", "exterior", "rp2", "rp1"]

const SCENES := {
	"P": "res://scenes/characters/player.tscn",
	"R": "res://scenes/characters/wheel_robot.tscn",
	"r": "res://scenes/characters/wheel_robot.tscn",
	"C": "res://scenes/characters/robocop.tscn",
	"G": "res://scenes/characters/robocop.tscn",
	"T": "res://scenes/characters/turret.tscn",
	"t": "res://scenes/characters/turret.tscn",
	"D": "res://scenes/characters/small_drone.tscn",
	"B": "res://scenes/characters/big_drone.tscn",
	"X": "res://scenes/level/exit_terminal.tscn",
}
const DOOR_CHARS := "aefhz"
# Sin la G, que ya es el robocop atado a su plataforma: con ella cada uno de
# esos robocops nacía con un interruptor sin compuerta encima
const SWITCH_CHARS := "AEFH"
const LEVEL_SCRIPTS := {
	"door": "res://scripts/level/level_door.gd",
	"switch": "res://scripts/level/level_switch.gd",
	"node": "res://scripts/level/hack_node.gd",
	"checkpoint": "res://scripts/level/checkpoint.gd",
}
const NAMES := {"P": "Prota", "R": "RobotLaser", "r": "RobotLaser", "C": "Robocop", "G": "Robocop", "T": "Torreta", "t": "Torreta", "D": "DronElectrico", "B": "DronGrande", "X": "TerminalSalida"}

var _rows: PackedStringArray
var _width: int
var _height: int
## [[última columna, estilo], ...] ordenado; ver la cabecera "zones".
var _zones: Array = []
## Rectángulos con un estilo propio, por encima del de su zona: [Rect2i, estilo].
var _regions: Array = []
## Cabecera "terminal_order: columns".
var _by_columns: bool = false
## Cabecera "terminals: x,y x,y ...": orden explícito de las terminales de nivel
## (columna y fila del mapa), para cuando no siguen ninguna de las dos reglas.
var _terminal_cells: Array[Vector2i] = []
## Capa de los pinchos sin corriente (`w`); se crea con el primero.
var _dry: TileMapLayer = null


func _init() -> void:
	var tile_set := _shared_tileset()
	if not OS.get_cmdline_user_args().is_empty() and OS.get_cmdline_user_args()[0] == "--restyle":
		# Modo "cambiar de estilo": repinta niveles ya hechos (ver _restyle)
		for entry in OS.get_cmdline_user_args().slice(1):
			_restyle(entry.get_slice("=", 0), entry.get_slice("=", 1), tile_set)
		quit()
		return
	var dir := DirAccess.open(LEVELS_DIR)
	var files := Array(dir.get_files()).filter(func(f: String) -> bool: return f.ends_with(".txt"))
	files.sort()
	var built: Array[String] = []
	var only := OS.get_cmdline_user_args()
	for file: String in files:
		if only.is_empty() or file.get_basename() in only:
			_build(LEVELS_DIR.path_join(file), tile_set)
		built.append(OUTPUT_DIR.path_join(file.get_basename() + ".tscn"))
	_create_sequence_if_missing(built)
	quit()


# --- Cambiar de estilo un nivel ya hecho ----------------------------------------

## Al repintar un nivel, las piezas de 2 de ancho de la fábrica se emparejan
## tramo a tramo (ver _factory_pair) en vez de por columnas pares del mapa.
var _factory_runs := false


## ¿Puede la columna x llevar media pieza de la clase y fila de [param mine]?
## Una pieza de 2 de alto necesita sus dos filas en la misma columna.
func _factory_fits(x: int, y: int, mine: Vector2i) -> bool:
	if x < 0 or x >= _width:
		return false
	if mine.x == FACTORY_BEAM:
		return _factory_slot(x, y) == mine
	var top := y - mine.y
	return _factory_slot(x, top) == Vector2i(mine.x, 0) and _factory_slot(x, top + 1) == Vector2i(mine.x, 1)


## Lugar de la celda dentro de su tramo: seguidas a izquierda y derecha, las
## columnas que pueden llevar la misma pieza se emparejan de dos en dos desde
## el principio del tramo. Devuelve (mitad 0/1, número de pieza), o (-1, 0) si
## la columna queda suelta (la última de un tramo impar).
func _factory_pair(x: int, y: int, mine: Vector2i) -> Vector2i:
	if not _factory_fits(x, y, mine):
		return Vector2i(-1, 0)
	var start := x
	while _factory_fits(start - 1, y, mine):
		start -= 1
	var end := x
	while _factory_fits(end + 1, y, mine):
		end += 1
	var index := x - start
	if index % 2 == 0 and x == end:
		return Vector2i(-1, 0)
	return Vector2i(index % 2, start * 31 + index / 2)


func _texture_of(layer: TileMapLayer, cell: Vector2i) -> String:
	var source := layer.tile_set.get_source(layer.get_cell_source_id(cell)) as TileSetAtlasSource
	return source.texture.resource_path if source and source.texture else ""


func _is_wall_fill(layer: TileMapLayer, cell: Vector2i) -> bool:
	return layer.get_cell_atlas_coords(cell) in [FILL, FILL_PLAIN] and _texture_of(layer, cell).ends_with("main/tileset.png")

const RESTYLE_TMP := "res://.restyle_tmp"
## Capas que no son suelo: trampas, cintas, fondos y barreras.
const RESTYLE_SKIP := ["Fondo", "FondoDesvan", "PinchosSecos", "Damage", "Spikes", "BarreraInvisible"]

## Repinta los bloques, las plataformas finas y el fondo de un nivel ya hecho
## (generado o dibujado a mano) con el estilo [param style], sin cambiar por
## dónde se pisa: la forma del nivel se lee de las colisiones de sus capas.
##
##   godot --headless --path . --script tools/build_levels.gd -- --restyle 07_el_nucleo=fabrica 14_cintas_gemelas=rp2
##
## Con "estilo:bloques" (09_prensa_hidraulica=fabrica:bloques) el fondo se deja como está.
## El resultado se guarda en RESTYLE_TMP; tools/restyle_levels.py traslada al
## nivel solo las capas cambiadas (guardar la escena entera desde aquí incrusta
## valores de las instancias y pierde los uid).
func _restyle(level: String, style_arg: String, tile_set: TileSet) -> void:
	var style := style_arg.get_slice(":", 0)
	var blocks_only := style_arg.get_slice(":", 1) == "bloques"
	if not style in STYLES:
		push_error("%s: estilo desconocido '%s'" % [level, style])
		return
	var path := OUTPUT_DIR.path_join(level + ".tscn")
	var level_root := (load(path) as PackedScene).instantiate() as Node2D

	# Capas de suelo (con colisión) y cintas
	var grounds: Array[TileMapLayer] = []
	var belts: Array[TileMapLayer] = []
	for layer: TileMapLayer in level_root.find_children("*", "TileMapLayer", true, false):
		if String(layer.name).begins_with("Corredora"):
			belts.append(layer)
		elif not String(layer.name) in RESTYLE_SKIP and layer.collision_enabled and layer.tile_set != null \
				and layer.tile_set.get_physics_layers_count() > 0 and not layer.get_used_cells().is_empty():
			grounds.append(layer)
	if grounds.is_empty():
		push_error("%s: no encuentro la capa de suelo" % level)
		return
	var fondo := level_root.get_node_or_null("Fondo") as TileMapLayer
	var box := grounds[0].get_used_rect()
	for layer in grounds:
		box = box.merge(layer.get_used_rect())
	if fondo and not fondo.get_used_cells().is_empty():
		box = box.merge(fondo.get_used_rect())
	var origin := box.position
	_width = box.size.x
	_height = box.size.y

	# El mapa, leído de las colisiones: # macizo, = atravesable, o otra pieza, > cinta
	var grid: Array[PackedByteArray] = []
	for y in _height:
		var row := PackedByteArray()
		row.resize(_width)
		row.fill(".".unicode_at(0))
		grid.append(row)
	for layer in belts:
		for cell in layer.get_used_cells():
			var at := cell - origin
			if at.x >= 0 and at.y >= 0 and at.x < _width and at.y < _height:
				grid[at.y][at.x] = ">".unicode_at(0)
	for layer in grounds:
		for cell in layer.get_used_cells():
			var at := cell - origin
			var data := layer.get_cell_tile_data(cell)
			var ch := "o"
			if data and data.get_collision_polygons_count(0) > 0:
				ch = "=" if data.is_collision_polygon_one_way(0, 0) else "#"
			elif _is_wall_fill(layer, cell):
				# El relleno interior de los muros del tileset base no tiene colisión
				ch = "#"
			grid[at.y][at.x] = ch.unicode_at(0)
	var rows: Array[String] = []
	for row in grid:
		rows.append(row.get_string_from_ascii())
	_rows = PackedStringArray(rows)
	_zones = [[1 << 30, style]]
	_regions = []

	# Se pinta en capas provisionales (en coordenadas del mapa) y se copia a las de verdad
	var new_ground := TileMapLayer.new()
	var new_fondo := TileMapLayer.new()
	new_ground.tile_set = tile_set
	new_fondo.tile_set = tile_set
	_dry = null
	# Las piezas de la fábrica son de 2 de ancho: aquí se emparejan dentro de
	# cada tramo, no por columnas pares del mapa (ver _factory_pair)
	_factory_runs = true
	_paint(new_fondo, new_ground)
	_factory_runs = false

	var main := grounds[0]
	for layer in grounds:
		if layer.get_used_cells().size() > main.get_used_cells().size():
			main = layer
	var changed: Array[String] = []
	var decor := {}
	for layer in grounds:
		if layer.tile_set != tile_set:
			# Tileset propio de la escena: se pasa al compartido. Lo que no es
			# bloque ni plataforma (pinchos, focos) se conserva si sale del
			# tileset principal, que en el compartido tiene las mismas piezas
			var kept := {}
			var shared := tile_set.get_source(SRC) as TileSetAtlasSource
			for cell in layer.get_used_cells():
				var at := cell - origin
				if _rows[at.y][at.x] != "o":
					continue
				var coords := layer.get_cell_atlas_coords(cell)
				if not _texture_of(layer, cell).ends_with("main/tileset.png") or not shared.has_tile(coords):
					print("AVISO %s: se pierde la pieza %s de %s" % [level, cell, layer.name])
				elif shared.get_tile_data(coords, 0).get_collision_polygons_count(0) > 0:
					# Aquí era decorado sin colisión y en el compartido la tiene:
					# pasa al fondo, que no choca
					if fondo:
						decor[cell] = coords
				else:
					kept[cell] = coords
			layer.clear()
			layer.tile_set = tile_set
			for cell: Vector2i in kept:
				layer.set_cell(cell, SRC, kept[cell])
		else:
			for cell in layer.get_used_cells():
				var at := cell - origin
				if _rows[at.y][at.x] in ["#", "="]:
					layer.erase_cell(cell)
		changed.append(String(level_root.get_path_to(layer)))
	for y in _height:
		for x in _width:
			if _rows[y][x] in ["#", "="]:
				var at := Vector2i(x, y)
				var alternative := new_ground.get_cell_alternative_tile(at)
				var data := new_ground.get_cell_tile_data(at)
				if _rows[y][x] == "#" and data and data.get_collision_polygons_count(0) > 0 and data.is_collision_polygon_one_way(0, 0):
					# La losa fina de RP2 es atravesable; donde el nivel tenía un
					# bloque macizo va su variante maciza (tile alternativo 1)
					alternative = 1
				main.set_cell(at + origin, new_ground.get_cell_source_id(at), new_ground.get_cell_atlas_coords(at), alternative)

	var wall := "-"
	if fondo and not blocks_only:
		var cells := fondo.get_used_cells()
		var area := fondo.get_used_rect().get_area()
		if area > 0 and cells.size() * 2 < area:
			# Fondo de columnas sueltas (el de las zonas "tech"): repintar solo
			# sus celdas dejaría las piezas del fondo nuevo a trozos, así que
			# se pinta todo el interior del nivel
			cells.clear()
			var inside := main.get_used_rect()
			for y in range(inside.position.y, inside.end.y):
				for x in range(inside.position.x, inside.end.x):
					cells.append(Vector2i(x, y))
		fondo.clear()
		for cell in cells:
			var at := cell - origin
			if _rows[at.y][at.x] != "#" and new_fondo.get_cell_source_id(at) != -1:
				fondo.set_cell(cell, new_fondo.get_cell_source_id(at), new_fondo.get_cell_atlas_coords(at))
		for cell: Vector2i in decor:
			fondo.set_cell(cell, SRC, decor[cell])
		changed.append("Fondo")
		# Los fondos RP1 y RP2 dejan huecos: detrás va un paño liso de su color
		if style == "rp2" or style == "tech":
			wall = "ParedTech|Color(0.1, 0.11, 0.2, 1)"
		elif style == "rp1":
			wall = "ParedRP1|Color(0, 0, 0.11372549, 1)"
		if wall != "-":
			wall += "|%d|%d|%d|%d" % [origin.x * TILE, origin.y * TILE, (origin.x + _width) * TILE, (origin.y + _height) * TILE]
	new_ground.free()
	new_fondo.free()

	DirAccess.make_dir_recursive_absolute(RESTYLE_TMP)
	var packed := PackedScene.new()
	packed.pack(level_root)
	var error := ResourceSaver.save(packed, RESTYLE_TMP.path_join(level + ".tscn"))
	print("RESTYLE\t%s\t%s\t%s\t%s\t%s" % [level, style, ",".join(changed), wall, "OK" if error == OK else "ERROR %d" % error])
	level_root.free()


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

	_read_zones(meta)
	_by_columns = String(meta.get("terminal_order", "")) == "columns"
	_terminal_cells.clear()
	for pair in String(meta.get("terminals", "")).split(" ", false):
		_terminal_cells.append(Vector2i(int(pair.get_slice(",", 0)), int(pair.get_slice(",", 1))))
	_dry = null
	var has_sky := false
	for zone: Array in _zones:
		has_sky = has_sky or zone[1] == "exterior"
	if has_sky:
		_add_sky(level_root)
	_add_dark_walls(level_root)
	_add_rp1_walls(level_root)
	var background := _add_layer(level_root, "Fondo", tile_set, -3)
	# El fondo es solo decorado: así puede usar tiles que en el TileSet tienen colisión
	background.collision_enabled = false
	background.occlusion_enabled = false
	var ground := _add_layer(level_root, "Suelo", tile_set, -2)
	_paint(background, ground)
	_add_conveyors(level_root, tile_set)

	_add_scripted(level_root, "Node", "FlyingGraph", "res://scripts/navigation/flying_graph.gd").set("tilemap", ground)
	var lighting := _add_scripted(level_root, "Node", "LevelLighting", "res://scripts/vfx/level_lighting.gd")
	if String(meta.get("theme", "")) == "exterior":
		# Al aire libre es de día: casi sin oscuridad
		lighting.set("darkness", Color(0.36, 0.4, 0.54))
		# Las siluetas, algo apagadas para que no compitan con las plataformas
		background.modulate = Color(0.8, 0.85, 0.95)
	var motes := _add_scripted(level_root, "CPUParticles2D", "AmbientParticles", "res://scripts/vfx/environment_particles.gd")
	motes.set("follow_camera", true)
	var camera := _add_scripted(level_root, "Camera2D", "Camera", "res://scripts/level/level_camera.gd") as Camera2D
	var zoom := float(meta.get("zoom", "2.4"))
	camera.zoom = Vector2(zoom, zoom)
	if meta.has("darkness"):
		lighting.set("darkness", Color(0.2, 0.22, 0.34).lerp(Color.WHITE, clampf(float(meta["darkness"]), 0.0, 1.0)))
	camera.set("level_bounds", Rect2(0, 0, _width * TILE, _height * TILE))
	_add_bounds(level_root)

	_spawn_entities(level_root, meta)
	_spawn_machines(level_root, meta)
	_spawn_signs(level_root, meta)
	if String(meta.get("lobby", "")) == "true":
		level_root.add_to_group("lobby", true)

	var packed := PackedScene.new()
	packed.pack(level_root)
	var out := OUTPUT_DIR.path_join(level_name + ".tscn")
	var error := ResourceSaver.save(packed, out)
	print("%s -> %s (%dx%d) %s" % [map_path.get_file(), out, _width, _height, "OK" if error == OK else "ERROR %d" % error])
	level_root.free()


## Muros invisibles por fuera de los cuatro bordes del mapa. Donde el mapa no
## tiene techo (zonas al aire libre) se podía saltar por encima del borde,
## andar sobre el tejado de la sala de al lado y caerse fuera del nivel.
func _add_bounds(level_root: Node) -> void:
	var bounds := StaticBody2D.new()
	bounds.name = "LimitesDelMapa"
	# Las mismas capas que los tiles macizos (ver physics_layer_0 del TileSet)
	bounds.collision_layer = 5
	bounds.collision_mask = 0
	level_root.add_child(bounds)
	bounds.owner = level_root
	var size := Vector2(_width * TILE, _height * TILE)
	var thick := 64.0
	var sides := {
		"Arriba": Rect2(-thick, -thick, size.x + thick * 2.0, thick),
		"Abajo": Rect2(-thick, size.y, size.x + thick * 2.0, thick),
		"Izquierda": Rect2(-thick, 0.0, thick, size.y),
		"Derecha": Rect2(size.x, 0.0, thick, size.y),
	}
	for side: String in sides:
		var rect: Rect2 = sides[side]
		var shape := RectangleShape2D.new()
		shape.size = rect.size
		var collision := CollisionShape2D.new()
		collision.name = side
		collision.shape = shape
		collision.position = rect.get_center()
		bounds.add_child(collision)
		collision.owner = level_root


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


# --- Estilos -------------------------------------------------------------------

func _read_zones(meta: Dictionary) -> void:
	_zones = []
	var default_style := "exterior" if String(meta.get("theme", "")) == "exterior" else "base"
	for entry in String(meta.get("zones", "")).split(",", false):
		var parts := entry.strip_edges().split(":")
		if parts.size() == 2 and parts[1].strip_edges() in STYLES:
			_zones.append([int(parts[0]), parts[1].strip_edges()])
		else:
			push_error("zona mal escrita: '%s' (formato columna:estilo)" % entry)
	_zones.append([1 << 30, default_style if _zones.is_empty() else _zones[-1][1]])
	_regions = []
	for entry in String(meta.get("regions", "")).split(";", false):
		var parts := entry.strip_edges().split(":")
		var box := parts[0].split(",") if parts.size() == 2 else PackedStringArray()
		if box.size() == 4 and parts[1].strip_edges() in STYLES:
			var from := Vector2i(int(box[0]), int(box[1]))
			var to := Vector2i(int(box[2]), int(box[3]))
			_regions.append([Rect2i(from, to - from + Vector2i.ONE), parts[1].strip_edges()])
		else:
			push_error("región mal escrita: '%s' (formato x0,y0,x1,y1:estilo)" % entry)


func _style_at(x: int, y: int = -1) -> String:
	if y >= 0:
		for region: Array in _regions:
			if (region[0] as Rect2i).has_point(Vector2i(x, y)):
				return region[1]
	for zone: Array in _zones:
		if x <= zone[0]:
			return zone[1]
	return "base"


## Familia de bloques de una columna: los estilos que comparten tileset.
func _family_at(x: int, y: int = -1) -> String:
	var style := _style_at(clampi(x, 0, _width - 1), y)
	return "tech" if style == "exterior" else style


## ¿Hay en (x, y) un bloque macizo del mismo material que el de la columna
## [param from_x]? En el cambio de zona cada material cierra su propio borde,
## en vez de fundirse con el del tileset vecino (las piezas no casan).
func _joined(from_x: int, x: int, y: int) -> bool:
	return _solid(x, y) and _family_at(x, y) == _family_at(from_x, y)


## Número fijo y de aspecto aleatorio para la celda (x, y): reparte variantes
## de un tile sin que se note el patrón y da siempre el mismo resultado.
func _noise(x: int, y: int) -> int:
	var h := (x * 374761393 + y * 668265263) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return h ^ (h >> 16)


## Celdas macizas seguidas que tiene encima (0 = es la superficie).
func _depth(x: int, y: int) -> int:
	var depth := 0
	while depth < 64 and y - depth - 1 >= 0 and _solid(x, y - depth - 1):
		depth += 1
	return depth


## Bloques del tileset RP2: un marco verde que rodea cada masa de bloques
## (esquinas y cantos según por dónde le queda el aire) y, dentro, relleno
## oscuro con paneles azules de 2x2 y alguna esfera, siempre enteros. Lo que
## solo tiene 1 de grosor usa sus propias piezas: losa, tabique o bloque suelto.
func _rp2_tile(x: int, y: int) -> Vector2i:
	var up := not _solid(x, y - 1)
	var down := not _solid(x, y + 1)
	# El borde del mapa cuenta como aire a los lados: así el marco de cada masa
	# se cierra también por fuera en vez de quedar abierto contra el borde
	var left := not _rp2_side(x, x - 1, y)
	var right := not _rp2_side(x, x + 1, y)
	if up and down:
		if left and right:
			return RP2_GEM
		return RP2_SLAB + Vector2i(0 if left else (2 if right else 1), 0)
	if left and right:
		return RP2_PILLAR + Vector2i(_noise(x, 0) % 2, 0 if up else (2 if down else 1))
	if up or down:
		var row := 1 if up else 5
		if left:
			return Vector2i(1, row)
		if right:
			return Vector2i(9, row)
		return Vector2i(_rp2_edge_column(x, y), row)
	if left or right:
		# Canto liso casi siempre; de vez en cuando, uno de los dos con remache
		var pick := _noise(x, y) % 9
		return Vector2i(1 if left else 9, 3 if pick == 0 else (4 if pick == 1 else 2))
	return _rp2_inner(x, y)


## Columna del atlas para una celda del canto de arriba o de abajo del marco.
## El marco trae un tramo de 4 piezas con un rebaje (columnas 2 a 5) y tres
## piezas sueltas (6 a 8): el tramo solo se pone si cabe entero antes de la
## esquina, para que el rebaje no quede cortado.
func _rp2_edge_column(x: int, y: int) -> int:
	var start := x
	while _rp2_is_edge(start - 1, y):
		start -= 1
	var end := x
	while _rp2_is_edge(end + 1, y):
		end += 1
	var at := start
	var singles := 2      # piezas sueltas desde el último tramo: dos seguidos se repiten demasiado
	while at <= end:
		var roll := _noise(at, y * 7 + 3) % 10
		if end - at >= 3 and roll < 3 and singles >= 2:
			if x < at + 4:
				return 2 + (x - at)
			at += 4
			singles = 0
		else:
			if x == at:
				return 6 + (roll % 3)
			at += 1
			singles += 1
	return 7


## ¿Es (x, y) una celda del canto de arriba o de abajo que no es esquina?
func _rp2_is_edge(x: int, y: int) -> bool:
	if not _solid(x, y) or _style_at(clampi(x, 0, _width - 1), y) != "rp2":
		return false
	var up := not _solid(x, y - 1)
	var down := not _solid(x, y + 1)
	return (up != down) and _rp2_side(x, x - 1, y) and _rp2_side(x, x + 1, y)


## ¿Sigue la masa de bloques RP2 de la columna [param from_x] en (x, y)?
func _rp2_side(from_x: int, x: int, y: int) -> bool:
	return x >= 0 and x < _width and _joined(from_x, x, y)


## ¿Queda (x, y) dentro de una masa de bloques RP2, sin tocar el aire?
func _rp2_is_inner(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= _width or y >= _height or _at(x, y) != "#" or _style_at(x, y) != "rp2":
		return false
	return _solid(x, y - 1) and _solid(x, y + 1) and _rp2_side(x, x - 1, y) and _rp2_side(x, x + 1, y)


## Interior de una masa de bloques: se reparte en casillas de 2x2 y cada una
## es un panel, una esfera o relleno oscuro. Una casilla que no cabe entera
## dentro (pegada a un canto) se queda de relleno: ninguna pieza sale cortada.
func _rp2_inner(x: int, y: int) -> Vector2i:
	var ax := x - (x & 1)
	var ay := y - ((_depth(x, y) - 1) & 1)
	for dx in 2:
		for dy in 2:
			if not _rp2_is_inner(ax + dx, ay + dy):
				return RP2_FILL
	var roll := _noise(ax, ay) % 100
	var piece := RP2_FILL
	if roll < 44:
		piece = RP2_PANEL
	elif roll < 62:
		piece = RP2_PANEL_DIM
	elif roll < 70:
		piece = RP2_ORB
	else:
		return RP2_FILL
	return piece + Vector2i(x - ax, y - ay)


## Fondo de las zonas RP2: pilares que van de arriba abajo cada 9 columnas y,
## en los huecos de 6 entre ellos, algún tubo o depósito. Devuelve (-1, -1)
## donde solo se ve la pared oscura.
func _rp2_background(x: int, y: int) -> Vector2i:
	var inside := posmod(x, RP2_BG_PERIOD)
	if inside < 3:
		return RP2_BG_PILLAR + Vector2i(inside, posmod(y, 5))
	var bay := x / RP2_BG_PERIOD
	var band := y >> 3
	var row := y & 7
	var roll := _noise(bay * 31 + 5, band * 17 + 9) % 10
	if roll < 3 and row == 3:
		return RP2_BG_PIPE + Vector2i(inside - 3, 0)
	if roll >= 3 and roll < 5 and row >= 2 and row <= 4:
		return RP2_BG_TANK + Vector2i(inside - 3, row - 2)
	return Vector2i(-1, -1)


# --- RP1: marcos naranjas y azules ------------------------------------------------

## ¿Hay en (x, y) un bloque del estilo RP1? Fuera de su región (y del mapa) no:
## así el marco de cada masa se cierra también donde la región se acaba.
func _rp1_at(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= _width or y >= _height:
		return false
	return _rows[y][x] == "#" and _style_at(x, y) == "rp1"


## Bloques del tileset RP1: un marco naranja y azul rodea cada masa de bloques
## y dentro va relleno oscuro con alguna pieza de 2x2, siempre entera. Los
## cantos de arriba y de abajo se componen pieza a pieza para que casen (ver
## _rp1_top y _rp1_bottom). Lo que solo tiene 1 de grosor usa sus propias
## piezas: losa, tabique o bloque suelto.
func _rp1_tile(x: int, y: int) -> Vector2i:
	var up := not _rp1_at(x, y - 1)
	var down := not _rp1_at(x, y + 1)
	var left := not _rp1_at(x - 1, y)
	var right := not _rp1_at(x + 1, y)
	if up and down:
		if left and right:
			return RP1_GEM
		return RP1_SLAB + Vector2i(0 if left else (2 if right else 1), 0)
	if left and right:
		# Tabique: cada tramo de 3 celdas es un modelo entero (arriba, centro, abajo)
		var top := y
		while _rp1_at(x, top - 1) and not _rp1_at(x - 1, top - 1) and not _rp1_at(x + 1, top - 1):
			top -= 1
		var model := _noise(x, top + (y - top) / 3) % 2
		var part := (y - top) % 3
		if down:
			part = 2
		elif up:
			part = 0
		return RP1_PILLAR + Vector2i(model, part)
	if up or down:
		var row := 5 if up else 8
		if left:
			return Vector2i(8, row)
		if right:
			return Vector2i(16, row)
		return Vector2i(_rp1_top(x, y) if up else _rp1_bottom(x, y), row)
	if left or right:
		return Vector2i(8 if left else 16, 6 + _noise(x, y) % 2)
	return _rp1_inner(x, y)


## ¿Es (x, y) una celda del canto de arriba (o de abajo) que no es esquina?
func _rp1_is_edge(x: int, y: int, top: bool) -> bool:
	if not _rp1_at(x, y) or not _rp1_at(x - 1, y) or not _rp1_at(x + 1, y):
		return false
	var up := not _rp1_at(x, y - 1)
	var down := not _rp1_at(x, y + 1)
	return up != down and up == top


## Columna del atlas para una celda del canto de arriba. Sus piezas alternan
## tramos naranjas y azules: cada una empieza en un color y acaba en otro, así
## que se encadenan de izquierda a derecha respetándolo, y el tramo siempre
## llega a la esquina en naranja, como la espera.
##   9: naranja con remache · 10 y 13: de naranja a azul · 11 y 14: azul · 12 y 15: de azul a naranja
func _rp1_top(x: int, y: int) -> int:
	var start := x
	while _rp1_is_edge(start - 1, y, true):
		start -= 1
	var end := x
	while _rp1_is_edge(end + 1, y, true):
		end += 1
	var blue := false
	var column := 9
	for at in range(start, x + 1):
		var left_over := end - at          # celdas que quedan después de esta
		var roll := _noise(at, y * 13 + 5) % 100
		if not blue:
			# El remache, de tarde en tarde: lo normal es abrir otro tramo azul
			if left_over >= 1 and roll < 90:
				column = 10 if roll % 2 == 0 else 13
				blue = true
			else:
				column = 9
		elif left_over == 0 or roll < 38:
			column = 12 if roll % 2 == 0 else 15
			blue = false
		else:
			column = 11 if roll % 3 == 0 else 14
	return column


## Columna del atlas para una celda del canto de abajo. A la izquierda de su
## remache el filo es azul oscuro y a la derecha azul claro, así que cada tramo
## lleva un único remache (11): antes de él, barras rojas (9 y 10); después,
## barra roja (12) o la losa azul clara, que se abre (13), sigue (14) y se cierra (15).
func _rp1_bottom(x: int, y: int) -> int:
	var start := x
	while _rp1_is_edge(start - 1, y, false):
		start -= 1
	var end := x
	while _rp1_is_edge(end + 1, y, false):
		end += 1
	var stud := start + _noise(start, y * 11 + 7) % mini(end - start + 1, 5)
	if x < stud:
		return 9 if _noise(x, y * 5 + 1) % 3 > 0 else 10
	if x == stud:
		return 11
	var slab := false
	var column := 12
	for at in range(stud + 1, x + 1):
		var left_over := end - at
		var roll := _noise(at, y * 17 + 3) % 100
		if not slab:
			if left_over >= 1 and roll < 45:
				column = 13
				slab = true
			else:
				column = 12
		elif left_over == 0 or roll < 40:
			column = 15
			slab = false
		else:
			column = 14
	return column


## ¿Queda (x, y) dentro de una masa de bloques RP1, sin tocar el aire?
func _rp1_is_inner(x: int, y: int) -> bool:
	return _rp1_at(x, y) and _rp1_at(x, y - 1) and _rp1_at(x, y + 1) and _rp1_at(x - 1, y) and _rp1_at(x + 1, y)


## Interior de una masa de bloques: casillas de 2x2 que casi siempre son
## relleno oscuro y, de vez en cuando, una cara naranja o una lente. Una casilla
## que no cabe entera dentro se queda de relleno: ninguna pieza sale cortada.
func _rp1_inner(x: int, y: int) -> Vector2i:
	var top := y
	while _rp1_is_inner(x, top - 1):
		top -= 1
	var ax := x - (x & 1)
	var ay := y - ((y - top) & 1)
	for dx in 2:
		for dy in 2:
			if not _rp1_is_inner(ax + dx, ay + dy):
				return RP1_FILL
	# De cada cuatro casillas seguidas solo una puede llevar pieza: salen espaciadas
	if (ax >> 1) % 4 != _noise(ay, 3) % 4:
		return RP1_FILL
	var roll := _noise(ax, ay) % 100
	if roll < 45:
		return RP1_ORB + Vector2i(x - ax, y - ay)
	if roll < 80:
		return RP1_LENS + Vector2i(x - ax, y - ay)
	return RP1_FILL


## Fondo de las regiones RP1: columnas finas cada 12 celdas, de techo a suelo,
## y entre ellas chapas oscuras de 5x3 colgadas desde el techo. Donde no cabe
## una chapa entera se ve el paño liso. Devuelve (-1, -1) si no hay pieza.
func _rp1_background(x: int, y: int) -> Vector2i:
	var above := 0                      # celdas de aire que tiene encima
	while _at(x, y - above - 1) != "#" and _style_at(x, y - above - 1) == "rp1":
		above += 1
	var below := 0
	while _at(x, y + below + 1) != "#" and _style_at(x, y + below + 1) == "rp1":
		below += 1
	var height := above + below + 1
	var inside := posmod(x - 4, RP1_BG_PERIOD)
	if inside < 2:
		# Columna: solo si a su compañera le pasa lo mismo de arriba abajo
		var mate := x + (1 if inside == 0 else -1)
		if height < 5 or _at(mate, y - above - 1) != "#" or _at(mate, y + below + 1) != "#" or _at(mate, y) == "#":
			return Vector2i(-1, -1)
		var row := 3 + (above & 1)
		if above < 3:
			row = above
		elif below < 2:
			row = 6 - below
		return RP1_BG_PILLAR + Vector2i(inside, row)
	var column := (inside - 2) % 5
	var band := above / 3
	if (band + 1) * 3 > height:
		return Vector2i(-1, -1)
	# La chapa entera tiene que caber a lo ancho, con el mismo techo en sus 5 celdas
	var first := x - column
	for dx in 5:
		if _at(first + dx, y) == "#" or _style_at(first + dx, y) != "rp1" or _at(first + dx, y - above - 1) != "#" or _at(first + dx, y - above) == "#":
			return Vector2i(-1, -1)
	var pick := _noise(first, y - above + band * 3) % 10
	if pick < 2:
		return Vector2i(-1, -1)          # hueco: alguna chapa falta
	return RP1_BG_PLATE + Vector2i(column, above % 3 + (3 if pick % 2 == 0 else 0))


## Bloques del tileset industrial rojo y azul: borde superior rojo, maquinaria
## a los lados e interior oscuro. Las piezas de 2 de grosor son plataformas huecas.
func _tech_tile(x: int, y: int) -> Vector2i:
	var depth := _depth(x, y)
	var air_below := not _solid(x, y + 1)
	# Muro del borde del mapa de 1 de grosor: con las piezas de canto salía la
	# misma válvula repetida de arriba abajo. Se pinta como media columna
	# metálica que asoma por el borde, con un anillo de luces de vez en cuando
	if depth > 0 and not air_below:
		if x == _width - 1 and not _solid(x - 1, y):
			return Vector2i(6, 5 if depth % 7 == 3 else 4)
		if x == 0 and not _solid(x + 1, y):
			return Vector2i(7, 5 if depth % 7 == 3 else 4)
	var column := 1 + (x % 4)
	if not _joined(x, x - 1, y):
		column = 0
	elif not _joined(x, x + 1, y):
		column = 5
	if depth == 0 and not air_below and not _solid(x, y + 2):
		return Vector2i(column, 0)
	if depth == 1 and air_below:
		return Vector2i(column, 1)
	if depth == 0:
		return Vector2i(column, 2)
	if depth == 1:
		return Vector2i(column, 3)
	if air_below:
		return Vector2i(column, 7)
	return Vector2i(column, 4 + (depth % 2))


## Bloques de la fábrica. El tileset no trae bordes ni esquinas: son piezas
## de 2x2 (paneles remachados, franjas de aviso) y vigas de 2x1. Cada celda se
## pinta como el cuarto que le toca de una pieza entera, para no cortar ninguna:
## - las dos filas de arriba de un bloque, franjas de aviso;
## - debajo, paneles de 2x2, de varios modelos repartidos sin patrón;
## - una fila suelta (bloque de 1 de grosor, o la que sobra abajo si el grosor
##   es impar), una viga;
## - una columna suelta (sin pareja para completar la pieza), cajas pequeñas.
func _factory_tile(x: int, y: int) -> Vector2i:
	var half := x % 2
	var partner := x + 1 - 2 * half
	var mine := _factory_slot(x, y)
	if _factory_runs:
		var pair := _factory_pair(x, y, mine)
		if pair.x < 0:
			return FACTORY_CRATE + Vector2i(0, (x + y) % 2)
		if mine.x == FACTORY_BEAM:
			return FACTORY_BEAM_TILE + Vector2i(pair.x, 0)
		if mine.x == FACTORY_STRIPES:
			return FACTORY_STRIPES_TILE + Vector2i(pair.x, mine.y)
		return _factory_panel(pair.y, y - mine.y) + Vector2i(pair.x, mine.y)
	if mine.x == FACTORY_BEAM:
		return FACTORY_BEAM_TILE + Vector2i(half, 0) if _factory_slot(partner, y).x == FACTORY_BEAM else FACTORY_CRATE
	# La pareja tiene que estar en la misma fila de la misma clase de pieza
	if _factory_slot(partner, y) != mine:
		return FACTORY_CRATE + Vector2i(0, (x + y) % 2)
	if mine.x == FACTORY_STRIPES:
		return FACTORY_STRIPES_TILE + Vector2i(half, mine.y)
	# Panel: el modelo se elige por pieza (no por celda), con la fila de arriba
	# de la pieza como referencia
	return _factory_panel(x >> 1, y - mine.y) + Vector2i(half, mine.y)


## Modelo de panel de la pieza número [param piece] cuya fila de arriba es [param top].
func _factory_panel(piece: int, top: int) -> Vector2i:
	var roll := _noise(piece, top) % 100
	for option: Array in FACTORY_PANEL_ODDS:
		if roll < option[0]:
			return FACTORY_PANELS[option[1]]
	return FACTORY_PANELS[0]


## Qué le toca a la celda (x, y) dentro de su bloque de fábrica:
## (clase de pieza, fila dentro de la pieza). (-1, 0) si no es de la fábrica.
func _factory_slot(x: int, y: int) -> Vector2i:
	if not _solid(x, y) or _family_at(x, y) != "fabrica":
		return Vector2i(-1, 0)
	var depth := _depth(x, y)
	var below := 0
	while below < 64 and _solid(x, y + below + 1) and y + below + 1 < _height:
		below += 1
	var thickness := depth + 1 + below
	# El borde de arriba del mapa no es una superficie: allí no hay franjas
	var capped := y - depth > 0
	if thickness == 1 or (thickness % 2 == 1 and below == 0):
		return Vector2i(FACTORY_BEAM, 0)
	if capped and depth < 2:
		return Vector2i(FACTORY_STRIPES, depth)
	return Vector2i(FACTORY_PANEL, (depth if capped else depth + (y - depth)) % 2)


## Fondo de una celda de aire según el estilo de su zona.
func _paint_background(background: TileMapLayer, x: int, y: int) -> void:
	var cell := Vector2i(x, y)
	match _style_at(x, y):
		"rp1":
			var tile := _rp1_background(x, y)
			if tile.x >= 0:
				background.set_cell(cell, SRC_RP1, tile)
		"exterior":
			var tile := _silhouette_tile(x, y)
			if tile.x >= 0:
				background.set_cell(cell, SRC_SILHOUETTE, tile)
		"fabrica":
			# Chapa azul marino lisa, con algún panel con aspa
			var tile := Vector2i(8 + (x % 2), y % 2)
			if ((x >> 1) * 5 + (y >> 1) * 11) % 23 == 0:
				tile = Vector2i(16 + (x % 2), 4 + (y % 2))
			background.set_cell(cell, SRC_FACTORY, tile)
		"rp2":
			var tile := _rp2_background(x, y)
			if tile.x >= 0:
				background.set_cell(cell, SRC_RP2, tile)
		"tech":
			# Negro, con columnas de maquinaria cada pocos tiles
			if (x >> 1) % 5 == 2:
				background.set_cell(cell, 6, Vector2i(6 + (x % 2), 3 + (y % 3)))
		_:
			# Siempre el panel: las piezas sueltas del tileset son casi todo
			# transparencia y, puestas en su lugar, dejaban un hueco negro en la pared
			background.set_cell(cell, SRC, BACKGROUND + Vector2i(x % 2, y % 2))


## Siluetas del fondo al aire libre: bloques de edificio de 6 de ancho y
## torres de 2, de alturas distintas, que nacen del borde inferior del mapa.
## Devuelve (-1, -1) donde solo se ve cielo.
func _silhouette_tile(x: int, y: int) -> Vector2i:
	var slot := x >> 3
	var inside := x % 8
	var seed_value := (slot * 2654435761) % 97
	if seed_value % 3 == 0:
		# Edificio de 6 columnas
		var top := _height - 5 - (seed_value % 7)
		if inside >= 6 or y < top:
			return Vector2i(-1, -1)
		var row := 2 + (y - top) if y - top < 2 else 4 + ((y - top) % 2)
		return Vector2i(inside, row)
	if seed_value % 3 == 1:
		# Torre de 2 columnas
		var top := _height - 8 - (seed_value % 9)
		if inside < 3 or inside > 4 or y < top:
			return Vector2i(-1, -1)
		var row := 2 if y == top else 3 + ((y - top - 1) % 3)
		return Vector2i(6 + (inside - 3), row)
	return Vector2i(-1, -1)


## Pared de fondo de las zonas "tech": su decorado es negro con columnas
## sueltas, y sin nada detrás las luces solo se veían recortadas sobre las
## columnas (un rectángulo). Un paño casi negro les da dónde dibujarse.
func _add_dark_walls(level_root: Node) -> void:
	var start := 0
	for zone: Array in _zones:
		var end: int = mini(zone[0], _width - 1)
		if zone[1] in ["tech", "rp2"] and end >= start:
			var wall := Polygon2D.new()
			wall.name = "ParedTech"
			wall.color = Color(0.1, 0.11, 0.2)
			wall.z_index = -4
			var left := float(start * TILE)
			var right := float((end + 1) * TILE)
			wall.polygon = PackedVector2Array([Vector2(left, 0), Vector2(right, 0), Vector2(right, _height * TILE), Vector2(left, _height * TILE)])
			level_root.add_child(wall)
			wall.owner = level_root
		start = end + 1


## Paño de fondo de las regiones RP1: el azul casi negro de sus chapas.
func _add_rp1_walls(level_root: Node) -> void:
	for region: Array in _regions:
		if region[1] != "rp1":
			continue
		var box := region[0] as Rect2i
		var panel := Polygon2D.new()
		panel.name = "ParedRP1"
		panel.color = Color8(0, 0, 29)
		panel.z_index = -4
		var from := Vector2(box.position * TILE)
		var to := Vector2(box.end * TILE)
		panel.polygon = PackedVector2Array([from, Vector2(to.x, from.y), to, Vector2(from.x, to.y)])
		level_root.add_child(panel)
		panel.owner = level_root


## Cielo: la baldosa de fondo lejano repetida por todo el nivel (y un margen).
func _add_sky(level_root: Node) -> void:
	var sky := Sprite2D.new()
	sky.name = "Cielo"
	sky.texture = load(SKY_TEXTURE)
	sky.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	sky.region_enabled = true
	var margin := 320.0
	sky.region_rect = Rect2(0, 0, _width * TILE + margin * 2.0, _height * TILE + margin * 2.0)
	sky.centered = false
	sky.position = Vector2(-margin, -margin)
	sky.z_index = -5
	# Atenuado: con el cielo a pleno brillo los conos de visión se quemaban en blanco
	sky.modulate = Color(0.3, 0.35, 0.5)
	level_root.add_child(sky)
	sky.owner = level_root


## Cintas transportadoras: van en sus propias capas porque el empuje se decide
## por el nombre de la capa que pisa el cuerpo (ver scripts/level/conveyor.gd).
func _add_conveyors(level_root: Node, tile_set: TileSet) -> void:
	var dead := 0
	for ch: String in [">", "<", "_"]:
		var layer: TileMapLayer = null
		for y in _height:
			for x in _width:
				if _at(x, y) != ch:
					continue
				if layer == null:
					# La averiada va en una capa con otro nombre: ni empuja ni se anima
					var layer_name := "CorredoraApagada" if ch == "_" else ("CorredoraDerecha" if ch == ">" else "CorredoraIzquierda")
					layer = _add_layer(level_root, layer_name, tile_set, -2)
					if ch == "_":
						layer.modulate = Color(0.55, 0.58, 0.68)
				if ch == "_" and _at(x - 1, y) != ch:
					# Un nodo por tramo, que suelta chispas a lo largo de la cinta
					var run := 0
					while _at(x + run, y) == ch:
						run += 1
					dead += 1
					var sparks := _add_scripted(level_root, "Node2D", "CintaAveriada%d" % dead, "res://scripts/level/dead_conveyor.gd") as Node2D
					sparks.position = Vector2(x * TILE, y * TILE)
					sparks.set("length", float(run * TILE))
				# El tileset solo trae el remate derecho: el izquierdo es el mismo volteado
				var cell := Vector2i(x, y)
				if _at(x + 1, y) != ch:
					layer.set_cell(cell, SRC_FACTORY, CONVEYOR_END)
				elif _at(x - 1, y) != ch:
					layer.set_cell(cell, SRC_FACTORY, CONVEYOR_END, TileSetAtlasSource.TRANSFORM_FLIP_H)
				else:
					layer.set_cell(cell, SRC_FACTORY, CONVEYOR_BELT)


## Pistones y puertas automáticas.
func _spawn_machines(level_root: Node, meta: Dictionary) -> void:
	var pistons := 0
	var doors := 0
	var lasers := 0
	var runs := 0
	for y in _height:
		for x in _width:
			var ch := _at(x, y)
			if ch == "v":
				pistons += 1
				var piston := _add_scripted(level_root, "Node2D", "Piston%d" % pistons, "res://scripts/level/piston_trap.gd") as Node2D
				piston.position = Vector2((x + 1) * TILE, y * TILE)
				piston.set("start_delay", 0.35 * ((pistons - 1) % 4))
				if meta.has("piston_damage"):
					piston.set("damage", float(meta["piston_damage"]))
			elif (ch == "~" and _at(x - 1, y) != "~") or (ch == "!" and _at(x, y - 1) != "!"):
				# Cada tramo seguido es una línea de barreras (una por cada 3 celdas)
				# que se enciende a la vez; el tramo siguiente va a destiempo
				var step := Vector2i(1, 0) if ch == "~" else Vector2i(0, 1)
				var length := 0
				while _at(x + step.x * length, y + step.y * length) == ch:
					length += 1
				runs += 1
				for i in maxi(length / 3, 1):
					lasers += 1
					var laser: Node2D = load("res://scenes/level/laser_barrier.tscn").instantiate()
					laser.name = "BarreraLaser%d" % lasers
					# La barrera mide 3 celdas y su origen está en el centro
					var first := Vector2(x, y) + Vector2(step) * (i * 3.0)
					if ch == "~":
						laser.position = Vector2((first.x + 1.5) * TILE, (first.y + 0.5) * TILE)
						laser.rotation = PI * 0.5
					else:
						laser.position = Vector2((first.x + 0.5) * TILE, (first.y + 1.5) * TILE)
					laser.set("phase", 0.5 * ((runs - 1) % 2))
					level_root.add_child(laser)
					laser.owner = level_root
			elif ch == "d":
				doors += 1
				var door := _add_scripted(level_root, "StaticBody2D", "Puerta%d" % doors, "res://scripts/level/auto_door.gd") as Node2D
				door.position = Vector2((x + 1) * TILE, (y + 2) * TILE)


## Carteles: cabeceras "sign columna,fila: TEXTO".
func _spawn_signs(level_root: Node, meta: Dictionary) -> void:
	var count := 0
	for key: String in meta:
		if not key.begins_with("sign "):
			continue
		var coords := key.substr(5).split(",")
		if coords.size() != 2:
			push_error("cartel mal escrito: '%s' (formato sign columna,fila: TEXTO)" % key)
			continue
		count += 1
		var sign_label := Label.new()
		sign_label.name = "Cartel%d" % count
		sign_label.text = String(meta[key]).replace("\\n", "\n")
		sign_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sign_label.set("theme_override_font_sizes/font_size", 16)
		sign_label.set("theme_override_colors/font_color", Color(0.55, 0.95, 1.0))
		sign_label.set("theme_override_colors/font_outline_color", Color(0.02, 0.03, 0.08))
		sign_label.set("theme_override_constants/outline_size", 6)
		sign_label.scale = Vector2(0.35, 0.35)
		sign_label.size = Vector2(400, 40)
		sign_label.position = Vector2((int(coords[0]) + 0.5) * TILE - 70.0, (int(coords[1]) + 0.5) * TILE - 7.0)
		sign_label.z_index = -1
		# Sin sombrear: se leen aunque el nivel esté a oscuras
		var unshaded := CanvasItemMaterial.new()
		unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		sign_label.material = unshaded
		sign_label.modulate = Color(1, 1, 1, 0.85)
		level_root.add_child(sign_label)
		sign_label.owner = level_root


func _paint(background: TileMapLayer, ground: TileMapLayer) -> void:
	for y in _height:
		for x in _width:
			var cell := Vector2i(x, y)
			var ch := _at(x, y)
			if ch == "#":
				match _style_at(x, y):
					"rp1":
						ground.set_cell(cell, SRC_RP1, _rp1_tile(x, y))
					"tech", "exterior":
						ground.set_cell(cell, SRC_TECH, _tech_tile(x, y))
					"fabrica":
						ground.set_cell(cell, SRC_FACTORY, _factory_tile(x, y))
					"rp2":
						ground.set_cell(cell, SRC_RP2, _rp2_tile(x, y))
					_:
						ground.set_cell(cell, SRC, _wall_tile(x, y))
				continue
			if ch == ">" or ch == "<" or ch == "_":
				continue

			_paint_background(background, x, y)

			match ch:
				"=":
					var left := _at(x - 1, y) == "="
					var right := _at(x + 1, y) == "="
					var tile := PLATFORM_MID
					if not left and right:
						tile = PLATFORM_LEFT
					elif left and not right:
						tile = PLATFORM_RIGHT
					if _style_at(x, y) == "rp1":
						# La plataforma naranja y azul del propio RP1
						ground.set_cell(cell, SRC_RP1, RP1_PLATFORM + Vector2i(tile.x if tile.x < 2 else 2, 0))
					elif _style_at(x, y) == "rp2":
						# La plataforma verde y azul del propio RP2
						ground.set_cell(cell, SRC_RP2, RP2_PLATFORM + Vector2i(tile.x if tile.x < 2 else 2, 0))
					elif _style_at(x, y) in ["tech", "exterior", "fabrica"]:
						# Versión fábrica: la misma plataforma con lo verde en naranja,
						# a juego con los tilesets rojos y de franjas de aviso
						ground.set_cell(cell, SRC_ORANGE, Vector2i(tile.x, 0))
					else:
						ground.set_cell(cell, SRC, tile)
				"^":
					ground.set_cell(cell, SRC, SPIKES[(x * 3 + y) % SPIKES.size()])
				"w":
					# Sin corriente: van en su propia capa, que es como TileHazards los distingue
					if _dry == null:
						_dry = _add_layer(ground.get_parent(), "PinchosSecos", ground.tile_set, -2)
						_dry.modulate = Color(0.62, 0.66, 0.78)
					_dry.set_cell(cell, SRC, SPIKES[(x * 3 + y) % SPIKES.size()])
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
	var left := not _joined(x, x - 1, y)
	var right := not _joined(x, x + 1, y)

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
	if not _joined(x, x + 1, y + 1):
		return INNER["se"]
	if not _joined(x, x - 1, y + 1):
		return INNER["sw"]
	if not _joined(x, x + 1, y - 1):
		return INNER["ne"]
	if not _joined(x, x - 1, y - 1):
		return INNER["nw"]
	# Interior: casi todo liso, con rejillas salpicadas para que un muro grande
	# no sea la misma baldosa repetida
	return FILL if _noise(x, y) % 100 < 22 else FILL_PLAIN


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
					var kind: String = "C" if ch == "G" else ch.to_upper()
					counters[kind] = counters.get(kind, 0) + 1
					var count: int = counters[kind]
					node.name = NAMES[ch] if count == 1 and ch in ["P", "X"] else "%s%d" % [NAMES[ch], count]
					node.position = center
					if ch in "RrCGTt":
						# Los que andan: con los pies justo sobre el suelo de su celda. Si
						# nacieran hundidos en una plataforma atravesable, se caerían por ella.
						node.position.y = (y + 1) * TILE - _feet(node) - 0.5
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
					if ch == "t":
						node.set_meta(&"faces_left", true)
					if ch == "G":
						node.set_meta(&"platform_bound", true)
					level_root.add_child(node)
					node.owner = level_root
				elif ch.is_valid_int() and ch != "0":
					portals[ch] = _make_socket(level_root, "Enchufe" + "ABCDEFGHI"[int(ch) - 1], center)
					if String(meta.get("lobby", "")) == "true":
						# En el lobby son solo para moverse: ni expulsan ni se quedan en espera
						portals[ch].set("stay_time", 0.0)
						portals[ch].set("reentry_cooldown", 0.0)
				elif ch == "N":
					var index: int = _terminal_order().find(Vector2i(x, y))
					var level_terminal: Node2D = load(SCENES["X"]).instantiate()
					level_terminal.set_script(load("res://scripts/level/level_terminal.gd"))
					level_terminal.set("level_index", index)
					# El récord se escribe a la derecha; si ahí hay pared u otra pieza, a la izquierda
					var blocked := false
					for dx in range(1, 4):
						if _at(x + dx, y) in ["#", "N", "d", "1", "2", "3", "4", "5", "6", "7", "8", "9"]:
							blocked = true
					if blocked:
						level_terminal.set("record_on_left", true)
					level_terminal.name = "TerminalNivel%d" % (index + 1)
					level_terminal.position = Vector2(center.x, (y + 1) * TILE)
					level_root.add_child(level_terminal)
					level_terminal.owner = level_root
				elif ch == "x":
					counters["x"] = counters.get("x", 0) + 1
					var dead := _add_scripted(level_root, "Node2D", "TerminalMuerta%d" % counters["x"], "res://scripts/level/broken_terminal.gd") as Node2D
					dead.position = Vector2(center.x, (y + 1) * TILE)
					# Una apagada, una rota; las rotas se tuercen a un lado y a otro
					dead.set("broken", counters["x"] % 2 == 0)
					dead.set("tilt", 0.16 if counters["x"] % 4 == 0 else -0.14)
				elif ch == "n":
					counters["n"] = counters.get("n", 0) + 1
					var hack := _add_scripted(level_root, "Area2D", "Nodo%d" % counters["n"], LEVEL_SCRIPTS["node"]) as Node2D
					hack.position = center
				elif ch == "s":
					counters["s"] = counters.get("s", 0) + 1
					var save := _add_scripted(level_root, "Area2D", "PuntoGuardado%d" % counters["s"], LEVEL_SCRIPTS["checkpoint"]) as Node2D
					save.position = Vector2(center.x, (y + 1) * TILE)

	# Los enchufes se enlazan en anillo por su número: dos son una pareja de ida
	# y vuelta; con más, el clic derecho los va recorriendo en orden
	# Cabecera "broken_sockets: 2,3": esos nacen averiados hasta que el virus los toca
	for number in String(meta.get("broken_sockets", "")).split(",", false):
		if portals.has(number.strip_edges()):
			portals[number.strip_edges()].set("broken", true)
	var ring := portals.keys()
	ring.sort()
	if ring.size() >= 2:
		for i in ring.size():
			portals[ring[i]].set("destination", portals[ring[(i + 1) % ring.size()]])

	_spawn_doors_and_switches(level_root, meta)


## Celdas con terminal de nivel, en el orden en que se numeran: primero el piso
## de abajo y, dentro de cada piso, de izquierda a derecha.
func _terminal_order() -> Array[Vector2i]:
	if not _terminal_cells.is_empty():
		return _terminal_cells
	var cells: Array[Vector2i] = []
	if _by_columns:
		for x in _width:
			for y in range(_height - 1, -1, -1):
				if _at(x, y) == "N":
					cells.append(Vector2i(x, y))
		return cells
	for y in range(_height - 1, -1, -1):
		for x in _width:
			if _at(x, y) == "N":
				cells.append(Vector2i(x, y))
	return cells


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


## Distancia del origen de un enemigo a la base de su colisión con el terreno.
func _feet(node: Node) -> float:
	var collider := node.get_node_or_null("TerrainCollision") as CollisionShape2D
	if collider == null or collider.shape == null:
		return TILE * 0.5
	return collider.position.y + collider.shape.get_rect().end.y * collider.scale.y


func _make_socket(level_root: Node, socket_name: String, center: Vector2) -> Area2D:
	var socket: Area2D = load("res://scenes/level/power_socket.tscn").instantiate()
	socket.name = socket_name
	socket.position = center
	level_root.add_child(socket)
	socket.owner = level_root
	return socket
