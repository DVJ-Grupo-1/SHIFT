class_name ProjectileTeam
extends RefCounted
## Utilidades de bando para proyectiles.
##
## Un proyectil no debe apuntar al TeamComponent de quien lo disparó: ese robot
## puede morir y liberarse mientras la bala sigue volando (y usar el nodo ya
## liberado rompía el juego), o cambiar de bando al ser poseído (y la bala
## cambiaba de bando en pleno vuelo). Cada proyectil lleva su propia copia.


## Crea en [param projectile] un TeamComponent con el bando actual de [param shooter_team].
static func copy_for(projectile: Node, shooter_team: TeamComponent) -> TeamComponent:
	var own := projectile.get_node_or_null("TeamComponent") as TeamComponent
	if own == null:
		own = TeamComponent.new()
		own.name = "TeamComponent"
		projectile.add_child(own)
	own.team = shooter_team.team
	return own


## Rival vivo más cercano a [param from] para un proyectil del bando [param team].
## Para el bando enemigo es el jugador (o el cuerpo que lleve puesto); para el
## del jugador, el enemigo más cercano que no sea su propio huésped.
static func nearest_rival(from: Node2D, team: TeamComponent, max_distance: float) -> Node2D:
	if team == null or not from.is_inside_tree():
		return null
	var tree := from.get_tree()
	var player := tree.get_first_node_in_group("player") as Node2D
	var possession := PossessionComponent.of(player)
	var host: Node2D = possession.current_host if possession and is_instance_valid(possession.current_host) else null

	if team.team == TeamComponent.Team.ENEMY:
		var victim: Node2D = host if host else player
		if not is_instance_valid(victim) or _is_dead(victim):
			return null
		return victim if from.global_position.distance_to(victim.global_position) <= max_distance else null

	var best: Node2D = null
	var best_distance := max_distance
	for enemy in Enemies.alive(from):
		if enemy == host:
			continue
		var distance := from.global_position.distance_to(aim_point(enemy))
		if distance <= best_distance:
			best_distance = distance
			best = enemy
	return best


## Punto al que apuntar de [param target]: el centro de su hurtbox (el origen de
## algunos robots cae en los pies o fuera del cuerpo).
static func aim_point(target: Node2D) -> Vector2:
	for child in target.get_children():
		if child is HurtboxComponent:
			for shape in child.get_children():
				if shape is CollisionShape2D:
					return shape.global_position
			return child.global_position
	return target.global_position


static func _is_dead(node: Node) -> bool:
	var health := node.get_node_or_null("HealthComponent") as HealthComponent
	return health != null and health.is_dead
