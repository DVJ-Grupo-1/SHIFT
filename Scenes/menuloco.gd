extends Control

@onready var menu_principal: VBoxContainer = $MenuPrincipal
@onready var selector_niveles: VBoxContainer = $SelectorNiveles

func _ready() -> void:
	# Asegura que al arrancar solo se vea el menú principal
	menu_principal.visible = true
	selector_niveles.visible = false

# --- BOTONES DEL MENÚ PRINCIPAL ---
func _on_play_pressed() -> void:
	menu_principal.visible = false
	selector_niveles.visible = true

func _on_quit_button_pressed() -> void:
	get_tree().quit()

# --- BOTONES DEL SELECTOR DE NIVELES ---
func _on_nivel_1_pressed() -> void:
	get_tree().change_scene_to_file("res://Niveles/level_1.tscn")

# func _on_nivel_2_pressed() -> void:
	# get_tree().change_scene_to_file("res://niveles/nivel2.tscn")

func _on_volver_pressed() -> void:
	selector_niveles.visible = false
	menu_principal.visible = true
