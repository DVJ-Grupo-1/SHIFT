@tool
class_name ArcbitFx2D
extends AnimatedSprite2D
## AnimatedSprite2D that places an ARCBIT effect on its pivot (e.g. the ground point of a strike)
## and can free itself after a one-shot animation.

## Free the node when a non-looping animation ends (ignored in the editor).
@export var free_when_done: bool = false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	apply_pivot()
	animation_finished.connect(_on_finished)
	if autoplay == "" and sprite_frames != null:
		var names := sprite_frames.get_animation_names()
		if names.size() > 0:
			play(names[0])


## Puts the effect's pivot (stored in the SpriteFrames metadata) on this node's position.
func apply_pivot() -> void:
	if sprite_frames == null:
		return
	centered = false
	offset = -Vector2(float(sprite_frames.get_meta(&"arcbit_pivot_x", 0)), float(sprite_frames.get_meta(&"arcbit_pivot_y", 0)))


## Plays an animation from the first frame.
func play_fx(anim: StringName = &"") -> void:
	apply_pivot()
	if anim == &"":
		anim = sprite_frames.get_animation_names()[0]
	frame = 0
	play(anim)


## Spawns a one-shot effect that frees itself when done.
static func spawn(parent: Node, effect_frames: SpriteFrames, pos: Vector2, anim: StringName = &"") -> ArcbitFx2D:
	var fx := ArcbitFx2D.new()
	fx.sprite_frames = effect_frames
	fx.free_when_done = true
	fx.position = pos
	parent.add_child(fx)
	fx.play_fx(anim)
	return fx


func _on_finished() -> void:
	if free_when_done and not Engine.is_editor_hint():
		queue_free()
