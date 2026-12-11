@tool
class_name ArcbitBeam2D
extends Node2D
## Modular pixel beam. Draws start + tiled body + end from this node's origin along +X.
## The muzzle sits on the origin, the impact sits at `length` pixels.

signal finished

enum State { IDLE, CHARGE, ON, LOOP, OFF }
enum Fit { STRETCH, CLIP }

const STATE_TAGS: Array[String] = ["", "charge", "on", "loop", "off"]

@export var frames: SpriteFrames:
	set(value):
		frames = value
		_read_meta()
		queue_redraw()
@export var length: float = 64.0:
	set(value):
		length = maxf(value, 0.0)
		queue_redraw()
@export var target: Node2D
@export var autostart: bool = true
@export var use_charge: bool = true
@export var mix_body_frames: bool = true
@export var speed_scale: float = 1.0
@export var fit: ArcbitBeam2D.Fit = ArcbitBeam2D.Fit.STRETCH

var state: ArcbitBeam2D.State = ArcbitBeam2D.State.IDLE

var _frame: int = 0
var _time: float = 0.0
var _muzzle_x: int = 0
var _impact_x: int = 0
var _start_w: int = 0
var _body_w: int = 16
var _h: int = 16
var _mix: bool = false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_read_meta()
	if autostart or Engine.is_editor_hint():
		fire()


func fire() -> void:
	if frames == null:
		return
	if use_charge and frames.has_animation(&"start_charge"):
		_enter(ArcbitBeam2D.State.CHARGE)
	else:
		_enter(ArcbitBeam2D.State.ON)


func stop() -> void:
	if state == ArcbitBeam2D.State.CHARGE or state == ArcbitBeam2D.State.ON or state == ArcbitBeam2D.State.LOOP:
		_enter(ArcbitBeam2D.State.OFF)


func is_active() -> bool:
	return state != ArcbitBeam2D.State.IDLE and state != ArcbitBeam2D.State.OFF


func _enter(s: ArcbitBeam2D.State) -> void:
	state = s
	_frame = 0
	_time = 0.0
	queue_redraw()


func _read_meta() -> void:
	if frames == null:
		return
	_muzzle_x = int(frames.get_meta(&"arcbit_muzzle_x", 0))
	_impact_x = int(frames.get_meta(&"arcbit_impact_x", 0))
	_start_w = int(frames.get_meta(&"arcbit_start_w", 0))
	_body_w = maxi(1, int(frames.get_meta(&"arcbit_body_w", 16)))
	_h = int(frames.get_meta(&"arcbit_h", 16))
	_mix = bool(frames.get_meta(&"arcbit_mix_frames", false))


func _anim(part: String) -> StringName:
	return StringName(part + "_" + STATE_TAGS[state])


func _process(delta: float) -> void:
	if target != null and is_instance_valid(target):
		var to: Vector2 = target.global_position - global_position
		global_rotation = to.angle()
		length = to.length() / maxf(absf(global_scale.x), 0.0001)
	if state == ArcbitBeam2D.State.IDLE or frames == null:
		return
	var anim: StringName = _anim("start")
	if not frames.has_animation(anim):
		_enter(ArcbitBeam2D.State.IDLE)
		return
	_time += delta * speed_scale
	var count: int = frames.get_frame_count(anim)
	var fps: float = maxf(frames.get_animation_speed(anim), 0.001)
	var dur: float = frames.get_frame_duration(anim, _frame) / fps
	while _time >= dur:
		_time -= dur
		_frame += 1
		if _frame >= count:
			match state:
				ArcbitBeam2D.State.CHARGE:
					_enter(ArcbitBeam2D.State.ON)
				ArcbitBeam2D.State.ON:
					_enter(ArcbitBeam2D.State.LOOP)
				ArcbitBeam2D.State.LOOP:
					_frame = 0
				ArcbitBeam2D.State.OFF:
					_enter(ArcbitBeam2D.State.IDLE)
					finished.emit()
					return
			anim = _anim("start")
			count = frames.get_frame_count(anim)
			fps = maxf(frames.get_animation_speed(anim), 0.001)
		dur = frames.get_frame_duration(anim, _frame) / fps
	queue_redraw()


func _draw_part(part: String, frame: int, pos: Vector2, clip_w: int = -1, dest_w: int = -1) -> void:
	var anim: StringName = _anim(part)
	if not frames.has_animation(anim):
		return
	var tex: AtlasTexture = frames.get_frame_texture(anim, mini(frame, frames.get_frame_count(anim) - 1)) as AtlasTexture
	if tex == null:
		return
	var src: Rect2 = tex.region
	if clip_w >= 0:
		src.size.x = mini(clip_w, int(src.size.x))
	var size: Vector2 = src.size
	if dest_w > 0:
		size.x = dest_w
	draw_texture_rect_region(tex.atlas, Rect2(pos, size), src)


func _draw() -> void:
	if frames == null or state == ArcbitBeam2D.State.IDLE:
		return
	var py: float = float(int((_h - 1) / 2.0))
	_draw_part("start", _frame, Vector2(-_muzzle_x, -py))
	if state == ArcbitBeam2D.State.CHARGE:
		return
	var body_from: int = _start_w - _muzzle_x
	var end_left: int = int(round(length)) - _impact_x
	var span: int = end_left - body_from
	var n: int = frames.get_frame_count(_anim("body"))
	if span > 0:
		var tiles: int = maxi(1, int(round(float(span) / _body_w))) if fit == ArcbitBeam2D.Fit.STRETCH else int(ceil(float(span) / _body_w))
		for i in range(tiles):
			var f: int = _frame
			if _mix and mix_body_frames and state == ArcbitBeam2D.State.LOOP and n > 0:
				f = (_frame + i * 2) % n
			if fit == ArcbitBeam2D.Fit.STRETCH:
				var x0: int = body_from + int(round(float(span) * i / tiles))
				var x1: int = body_from + int(round(float(span) * (i + 1) / tiles))
				_draw_part("body", f, Vector2(x0, -py), -1, x1 - x0)
			else:
				var x: int = body_from + i * _body_w
				_draw_part("body", f, Vector2(x, -py), end_left - x)
	_draw_part("end", _frame, Vector2(maxi(end_left, body_from - _impact_x), -py))
