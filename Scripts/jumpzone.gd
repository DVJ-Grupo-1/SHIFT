class_name JumpZone
extends Area2D

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _on_body_entered(body: Node2D) -> void:
	var sensor = body.get_node_or_null("JumpSensorComponent") as JumpSensorComponent
	if sensor:
		sensor.in_jump_zone = true

func _on_body_exited(body: Node2D) -> void:
	var sensor = body.get_node_or_null("JumpSensorComponent") as JumpSensorComponent
	if sensor:
		sensor.in_jump_zone = false
