class_name LevelTerminal
extends ExitTerminal
## Terminal del lobby: lleva a un nivel de la secuencia. Si ese nivel está
## desbloqueado se enciende y el jugador entra poseyéndola con el salto de
## posesión; si no, está apagada y lo rechaza.
##
## Muestra encima el número del nivel: verde si se puede entrar, rojo si no.

## Posición del nivel en Niveles/secuencia_niveles.tres (0 = el primero).
@export var level_index: int = 0


func _ready() -> void:
	super._ready()
	_return_player.call_deferred()


## Escena a la que lleva, o "" si la secuencia no tiene tantos niveles.
func level_path() -> String:
	var sequence := LevelSequence.load_default()
	if sequence == null or level_index < 0 or level_index >= sequence.levels.size():
		return ""
	return LevelSequence.normalize(sequence.levels[level_index])


func is_available() -> bool:
	return not level_path().is_empty() and GameProgress.is_unlocked(level_index)


func remaining() -> int:
	return 0 if is_available() else 1


func objective_text() -> String:
	var path := level_path()
	if path.is_empty():
		return "NIVEL %d · PRÓXIMAMENTE" % (level_index + 1)
	if not is_available():
		return "NIVEL %d · BLOQUEADO" % (level_index + 1)
	return "NIVEL %d · %s" % [level_index + 1, LevelSequence.title_of(path).to_upper()]


func _refresh() -> void:
	if is_available() and not is_unlocked:
		_set_unlocked(true, true)
	# El contador de la terminal hace aquí de rótulo con el número del nivel
	_counter.text = str(level_index + 1)
	_counter.color = READY_COLOR if is_unlocked else LOCKED_COLOR
	_counter.visible = true


## En vez de la pantalla de victoria, la transferencia al nivel elegido.
func _finish() -> void:
	await get_tree().create_timer(exit_delay).timeout
	if is_inside_tree():
		LevelTransition.go(self, level_path(), _sprite.global_position, READY_COLOR)


## Al volver de un nivel, el jugador aparece junto a la terminal por la que entró.
func _return_player() -> void:
	if GameProgress.last_played.is_empty() or GameProgress.last_played != level_path():
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player:
		# Junto a su terminal y a su altura (el lobby tiene varios pisos)
		player.global_position = Vector2(global_position.x - 22.0, global_position.y - 12.0)
		GameProgress.last_played = ""
