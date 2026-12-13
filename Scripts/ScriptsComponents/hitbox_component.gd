class_name HitboxComponent
extends Area2D

@export var damage: float = 10.0
@export var team: TeamComponent
## Peligro del entorno (barreras láser, trampas): daña a cualquier bando y no necesita team.
@export var hits_everyone: bool = false
