extends Label

# RESPONSIBILITY: Show whose turn it is without delaying or advancing turns.
## TUNE: Seconds for the hand dimming and enemy-turn banner transition; smaller = faster.
const FADE_SECONDS: float = 0.2
var enemy_active: bool = false
var transition: Tween
var resting_y: float
var base_resting_y: float
var _hand := Rect2()


func _ready() -> void:
	base_resting_y = position.y - (get_parent().size.y - 720.0)
	resting_y = position.y
	# The live card row owns placement; scene center/bottom anchors must not
	# additionally move the banner after a resize has fitted that row.
	var initial := get_rect()
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	position = initial.position
	size = initial.size
	get_parent().resized.connect(_fit_banner)
	position.y = resting_y - 100.0
	modulate.a = 0.0


func show_enemy_turn(active: bool, slots: Array[NodePath]) -> void:
	if active == enemy_active:
		return
	enemy_active = active
	if transition:
		transition.kill()
	transition = create_tween().set_parallel(true)
	transition.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	transition.tween_property(
		self, "position:y", resting_y if active else resting_y - 100.0, FADE_SECONDS
	)
	transition.tween_property(self, "modulate:a", 1.0 if active else 0.0, FADE_SECONDS)
	for path in slots:
		var card: Control = get_parent().get_node(path)
		transition.tween_property(
			card, "modulate", Color(0.48, 0.48, 0.48) if active else Color.WHITE, FADE_SECONDS
		)


func fit_hand(hand: Rect2) -> void:
	_hand = hand
	_fit_banner()


func _fit_banner() -> void:
	if transition:
		transition.kill()
	resting_y = base_resting_y + get_parent().size.y - 720.0
	if _hand.has_area():
		size.x = maxf(_hand.size.x, get_combined_minimum_size().x)
		position.x = _hand.get_center().x - size.x * 0.5
		resting_y = _hand.position.y - size.y - 8.0
	position.y = resting_y if enemy_active else resting_y - 100.0
	modulate.a = 1.0 if enemy_active else 0.0
	# Finish the hand fade if resizing interrupted its shared tween.
	for path in get_parent().card_slots:
		get_parent().get_node(path).modulate = (
			Color(0.48, 0.48, 0.48) if enemy_active else Color.WHITE
		)
