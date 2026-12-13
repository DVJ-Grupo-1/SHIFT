extends Area2D

var direction: Vector2 = Vector2.RIGHT
var speed: float = 50.0
@export var anim : AnimatedSprite2D

@export var lifetime: float = 3.0

func _ready() -> void:
	# Se autodestruye si no choca con nada tras unos segundos
	get_tree().create_timer(lifetime).timeout.connect(queue_free)
	# Si choca con el escenario (TileMapLayer), desaparece
	body_entered.connect(func(_body: Node2D): queue_free())
	anim.play("piun")

func _physics_process(delta: float) -> void:
	position += direction * speed * delta
	
