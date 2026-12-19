class_name HitboxComponent
extends Area2D

@export var damage: float = 10.0
@export var team: TeamComponent
## Peligro del entorno (barreras láser, trampas): daña a cualquier bando y no necesita team.
@export var hits_everyone: bool = false
## Daño cuando la víctima es del bando del jugador (a pie o en un huésped).
## Negativo = usa [member damage]. Permite que un ataque hiera al jugador sin
## dejar de ser letal contra enemigos.
@export var player_damage: float = -1.0
## Fuerza con la que empuja hacia atrás a quien golpea (0 = sin retroceso).
@export var knockback: float = 0.0
## Segundos que deja aturdido (sin ver ni moverse) al enemigo golpeado cuando
## el ataque es del bando del jugador. 0 = no aturde.
@export var stun_time: float = 0.0
