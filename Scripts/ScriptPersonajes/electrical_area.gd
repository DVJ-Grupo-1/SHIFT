extends Sprite2D

@export var min_alpha: float = 0.3  # Slightly translucent
@export var max_alpha: float = 1.0  # Fully opaque
@export var duration: float = 0.5   # Time (in seconds) for each fade

func transpaco() -> void:
	# Start at the translucent value
	modulate.a = min_alpha
	
	# Create an infinitely looping tween
	var tween = create_tween().set_loops()
	tween.set_trans(Tween.TRANS_SINE) # Smooth sine-wave easing
	tween.set_ease(Tween.EASE_IN_OUT)
	
	# Fade to opaque, then back to translucent
	tween.tween_property(self, "modulate:a", max_alpha, duration)
	tween.tween_property(self, "modulate:a", min_alpha, duration)
