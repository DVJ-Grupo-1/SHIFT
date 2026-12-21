class_name ProjectileTeam
extends RefCounted
## Utilidades de bando para proyectiles.
##
## Un proyectil no debe apuntar al TeamComponent de quien lo disparó: ese robot
## puede morir y liberarse mientras la bala sigue volando (y usar el nodo ya
## liberado rompía el juego), o cambiar de bando al ser poseído (y la bala
## cambiaba de bando en pleno vuelo). Cada proyectil lleva su propia copia.

## Capa de colisión del escenario («World»): lo que tapa la vista de un proyectil.
const WORLD_MASK := 1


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
## Con [param needs_sight] solo cuentan los que tiene a la vista: los que quedan
## al otro lado de una pared se descartan aunque estén más cerca.
static func nearest_rival(from: Node2D, team: TeamComponent, max_distance: float, needs_sight: bool = false) -> Node2D:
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
		if from.global_position.distance_to(victim.global_position) > max_distance:
			return null
		if needs_sight and not has_clear_line(from, aim_point(victim)):
			return null
		return victim

	var best: Node2D = null
	var best_distance := max_distance
	for enemy in Enemies.alive(from):
		if enemy == host:
			continue
		var point := aim_point(enemy)
		var distance := from.global_position.distance_to(point)
		# La vista se mira lo último: es un rayo, y solo hace falta para los que mejoran la marca
		if distance <= best_distance and (not needs_sight or has_clear_line(from, point)):
			best_distance = distance
			best = enemy
	return best


## ¿Hay línea recta sin muros entre [param from] y [param to]? Las plataformas
## atravesables no cuentan cuando el punto queda más arriba: un proyectil las
## cruza desde abajo (ver OneWayPlatforms.projectile_hits_tiles).
static func has_clear_line(from: Node2D, to: Vector2) -> bool:
	var space := from.get_world_2d().direct_space_state
	var origin := from.global_position
	var going_up := to.y < origin.y
	var start := origin
	# Límite de plataformas seguidas que puede cruzar un mismo rayo
	for i in 6:
		var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(start, to, WORLD_MASK))
		if hit.is_empty():
			return true
		if not (going_up and OneWayPlatforms.is_one_way_at(hit["collider"] as TileMapLayer, hit["position"], hit["normal"])):
			return false
		# Sigue desde el otro lado de la plataforma
		start = hit["position"] + (to - origin).normalized() * 12.0
		if (to - start).dot(to - origin) <= 0.0:
			return true
	return false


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
