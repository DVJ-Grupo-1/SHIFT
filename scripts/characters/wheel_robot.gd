extends CharacterBody2D

@export var facing_right: bool = true
@export var animation_comp: AnimationComponent
@export var vision_node: VisionNode

func _ready() -> void:
	if animation_comp and animation_comp.sprite:
		animation_comp.sprite.flip_h = not facing_right
	if vision_node:
		vision_node.facing_right = facing_right
