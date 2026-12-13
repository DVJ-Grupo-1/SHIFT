class_name TeamComponent
extends Node

enum Team { PLAYER, ENEMY }

signal team_changed(new_team: Team)

@export var team: Team = Team.ENEMY:
	set(value):
		if team == value:
			return
		team = value
		team_changed.emit(team)

func is_hostile_to(other: TeamComponent) -> bool:
	if other == null:
		return false
	return team != other.team
