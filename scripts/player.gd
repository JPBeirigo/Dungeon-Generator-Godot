extends CharacterBody2D

const SPEED = 300.0

@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D

enum State {
	IDLE,
	WALKING
}

var current_state = State.IDLE

func _physics_process(delta: float) -> void:
	var direction := Vector2(
		Input.get_axis("ui_left", "ui_right"),
		Input.get_axis("ui_up", "ui_down")
	)

	# Movimento SEM deslizamento
	if direction != Vector2.ZERO:
		velocity = direction.normalized() * SPEED
	else:
		velocity = Vector2.ZERO  # <-- para imediatamente

	move_and_slide()

	_update_state(direction)
	_update_animation(direction)


func _update_state(direction: Vector2) -> void:
	if direction == Vector2.ZERO:
		current_state = State.IDLE
	else:
		current_state = State.WALKING


func _update_animation(direction: Vector2) -> void:
	match current_state:
		State.IDLE:
			_play_anim("idle")
		State.WALKING:
			_play_anim("walking")

	# Flip horizontal (esquerda/direita)
	if direction.x != 0:
		animated_sprite_2d.flip_h = direction.x < 0


func _play_anim(name: String):
	if animated_sprite_2d.animation != name:
		animated_sprite_2d.play(name)
