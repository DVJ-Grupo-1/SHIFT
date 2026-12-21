extends SceneTree
## Pule niveles hechos a mano en el editor: les pone lo que los niveles generados
## (tools/build_levels.gd) traen de serie y que a mano se suele olvidar.
##
## Uso (con esas escenas cerradas en el editor):
##   godot --headless --path . --script tools/polish_levels.gd -- NivelH1 NivelH2
##   godot --headless --path . --script tools/polish_levels.gd -- NivelH1=SalaDeMaquinas
## Con "nivel=Nombre" además renombra la raíz, que es el título que se ve en el lobby.
##
## A cada nivel le añade, solo si le falta:
##   - Fondo: panel de pared detrás de todo el interior (lo que queda encerrado por
##     los muros), para que no se vea negro.
##   - FlyingGraph: sin él los drones no saben rodear los muros.
##   - AmbientParticles: las motas de ambiente.
##   - LevelCamera en la cámara, si era una Camera2D sin script.
## No mueve ni cambia nada de lo que ya hay, así que se puede repetir sin miedo.

const LEVELS_DIR := "res://levels"
const TILESET_PATH := "res://levels/tileset_niveles.tres"
## Fuente del atlas art/tilesets/main/tileset.png y su panel de fondo 2x2
## (los mismos que usa tools/build_levels.gd).
const SRC := 8
const BACKGROUND := Vector2i(0, 4)

const FLYING_GRAPH := "res://scripts/navigation/flying_graph.gd"
const PARTICLES := "res://scripts/vfx/environment_particles.gd"
const LIGHTING := "res://scripts/vfx/level_lighting.gd"
const CAMERA := "res://scripts/level/level_camera.gd"
## Capas que no son el suelo del nivel.
const NOT_GROUND: Array[String] = ["Fondo", "Damage", "Corredora", "Pinchos", "Spikes", "Background", "Barrera"]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Indica los niveles: -- NivelH1 NivelH2=NombreNuevo")
	for arg in args:
		var parts := arg.split("=")
		_polish(parts[0], parts[1] if parts.size() > 1 else "")
	quit()


func _polish(level: String, new_name: String) -> void:
	var path := LEVELS_DIR.path_join(level + ".tscn")
	var header := FileAccess.get_file_as_string(path).get_slice("\n", 0)
	var packed := load(path) as PackedScene
	if packed == null:
		push_error("%s: no se puede cargar" % path)
		return
	# Estado de edición: las escenas instanciadas siguen siendo instancias al guardar
	var level_root := packed.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	var done: Array[String] = []

	if not new_name.is_empty() and String(level_root.name) != new_name:
		level_root.name = new_name
		done.append("nombre")

	var ground := _find_ground(level_root)
	if ground == null:
		push_error("%s: no encuentro la capa del suelo" % path)
		level_root.free()
		return

	if level_root.get_node_or_null("Fondo") == null:
		var cells := _interior(ground)
		var background := TileMapLayer.new()
		background.name = "Fondo"
		background.tile_set = load(TILESET_PATH)
		background.z_index = -3
		# Solo decorado: el panel tiene colisión en el TileSet
		background.collision_enabled = false
		background.occlusion_enabled = false
		background.transform = ground.transform
		for cell in cells:
			background.set_cell(cell, SRC, BACKGROUND + Vector2i(posmod(cell.x, 2), posmod(cell.y, 2)))
		_add(level_root, background)
		level_root.move_child(background, 0)
		done.append("fondo (%d celdas)" % cells.size())

	if _with_script(level_root, FLYING_GRAPH) == null:
		var graph := Node.new()
		graph.name = "FlyingGraph"
		graph.set_script(load(FLYING_GRAPH))
		graph.set("tilemap", ground)
		_add(level_root, graph)
		done.append("FlyingGraph")

	var lighting := _with_script(level_root, LIGHTING)
	if lighting == null:
		lighting = Node.new()
		lighting.set_script(load(LIGHTING))
		_add(level_root, lighting)
		done.append("iluminación")
	if String(lighting.name) != "LevelLighting" and level_root.get_node_or_null("LevelLighting") == null:
		lighting.name = "LevelLighting"

	if _with_script(level_root, PARTICLES) == null:
		var motes := CPUParticles2D.new()
		motes.name = "AmbientParticles"
		motes.set_script(load(PARTICLES))
		motes.set("follow_camera", true)
		_add(level_root, motes)
		done.append("partículas")

	for child in level_root.get_children():
		if child is Camera2D and child.get_script() == null:
			child.set_script(load(CAMERA))
			done.append("LevelCamera")

	var out := PackedScene.new()
	out.pack(level_root)
	var error := ResourceSaver.save(out, path)
	if error == OK:
		_keep_uid(path, header)
	print("%s: %s %s" % [level, ", ".join(done) if not done.is_empty() else "nada que añadir", "OK" if error == OK else "ERROR %d" % error])
	level_root.free()


## Guardar desde un script suelto pierde el uid de la escena (la secuencia y otras
## escenas pueden usarlo): se devuelve a la cabecera tal como estaba. Los uid de
## los recursos que usa los repone el editor la próxima vez que guarde la escena.
func _keep_uid(path: String, old_header: String) -> void:
	var found := RegEx.create_from_string(' uid="[^"]+"').search(old_header)
	var text := FileAccess.get_file_as_string(path)
	var new_header := text.get_slice("\n", 0)
	if found == null or new_header.contains(" uid="):
		return
	var fixed := new_header.trim_suffix("]") + found.get_string() + "]"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(fixed + text.substr(new_header.length()))
	file.close()


func _add(level_root: Node, node: Node) -> void:
	level_root.add_child(node)
	node.owner = level_root


func _with_script(level_root: Node, script_path: String) -> Node:
	var wanted := load(script_path)
	for child in level_root.get_children():
		if child.get_script() == wanted:
			return child
	return null


## La capa de tiles con más celdas que no sea de trampas, cintas o decorado.
func _find_ground(level_root: Node) -> TileMapLayer:
	var best: TileMapLayer = null
	for child in level_root.get_children():
		var layer := child as TileMapLayer
		if layer == null or NOT_GROUND.any(func(prefix: String) -> bool: return String(layer.name).begins_with(prefix)):
			continue
		if best == null or layer.get_used_cells().size() > best.get_used_cells().size():
			best = layer
	return best


## Un tile es muro si tiene colisión maciza: las plataformas atravesables y el
## decorado sin colisión dejan ver el fondo.
func _is_wall(ground: TileMapLayer, cell: Vector2i) -> bool:
	var data := ground.get_cell_tile_data(cell)
	if data == null or data.get_collision_polygons_count(0) == 0:
		return false
	return not data.is_collision_polygon_one_way(0, 0)


## Celdas del interior del nivel: las que no son muro y a las que no se llega
## desde fuera. Si el nivel no está cerrado se devuelven todas las que no son muro.
func _interior(ground: TileMapLayer) -> Array[Vector2i]:
	var rect := ground.get_used_rect()
	var area := rect.grow(1)
	var outside := {}
	var queue: Array[Vector2i] = [area.position]
	outside[area.position] = true
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := cell + step
			if area.has_point(next) and not outside.has(next) and not _is_wall(ground, next):
				outside[next] = true
				queue.append(next)

	var inside: Array[Vector2i] = []
	var open: Array[Vector2i] = []
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var cell := Vector2i(x, y)
			if _is_wall(ground, cell):
				continue
			open.append(cell)
			if not outside.has(cell):
				inside.append(cell)
	if inside.is_empty():
		push_warning("%s: el nivel no está cerrado por muros; el fondo cubre todo el rectángulo" % ground.get_parent().name)
		return open
	return inside
