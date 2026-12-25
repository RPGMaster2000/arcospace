extends Node
## A short presentation-only lesson on the player's real first assault.
const Focus = preload("res://scripts/ui/focus_presentation.gd")
const Profile = preload("res://scripts/tutorial/tutorial_profile.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const LESSON := "assault.first"
enum Step { OBJECTIVE, LANE, CARD, PASS, DONE }

var host: Control
var focus: Focus
var step := Step.OBJECTIVE

static func eligible(normal_assault: bool) -> bool:
	return normal_assault and not Profile.skipped() and not Profile.seen(LESSON)

func _ready() -> void:
	focus = Focus.new()
	add_child(focus)
	focus.layer = 170
	Profile.events.changed.connect(_profile_changed)
	_profile_changed()

func _profile_changed() -> void:
	if not eligible(host.offer_assault_tutorial):
		step = Step.DONE
		if focus.active: focus.dismiss(false, false)

func _finish() -> void:
	step = Step.DONE
	if focus.active: focus.dismiss(false, true)
	Profile.complete(LESSON)

func _advance(next: int) -> void:
	step = next
	if focus.active: focus.dismiss(false, false)

func lane_selected() -> void:
	if step == Step.LANE: _advance(Step.CARD)

func played_card() -> void:
	if step == Step.CARD: _advance(Step.PASS)

func _process(_delta: float) -> void:
	if step == Step.DONE or not is_instance_valid(host.model): return
	if not host.model.outcome.is_empty():
		_finish()
		return
	if host.busy or host.model.current_actor != "player" or host.bookends.visible \
			or host.help_overlay.shade.visible or host.settings_button.menu.shade.visible \
			or host.allocation_popup.shade.visible:
		if focus.active: focus.dismiss(false, false)
		return
	if focus.active: return
	var anchors := {}
	match step:
		Step.OBJECTIVE:
			anchors["lanes"] = host.lane_stack
			_show("Planetary Assault", "Capture two of the three lanes. Each lane contains three checkpoints. Destroy them to advance; losing two lanes means defeat. Blue formations are yours; red formations are the defenders.", anchors, [], _advance.bind(Step.LANE))
		Step.LANE:
			for i in host.lane_buttons.size():
				if host.model.active_lane(i):
					anchors["lane_%d" % i] = host.lane_buttons[i]
			_show("Choose a lane", "Tap a lane above to direct your next local card. The colored fill shows its capture progress. Health bars and blue armor icons show the strength of the opposing formations.", anchors, anchors.keys())
		Step.CARD:
			for i in host.cards.size():
				if host.model.can_use("player", i, host.selected, false) and not host.model.is_global_order("player", i, false):
					anchors["card_%d" % i] = host.cards[i]
			var copy := "Play a highlighted card to affect the selected lane. Damage and repairs target its formations. Resources and production are shared across all lanes."
			if anchors.is_empty():
				for i in host.cards.size():
					if host.model.can_use("player", i, host.selected, false):
						anchors["card_%d" % i] = host.cards[i]
				copy = "No local card is affordable right now. Play an available shared-resource card or pass; you can target a lane when a local card is available."
				anchors["pass"] = host.pass_button
			_show("Play an order", copy, anchors, anchors.keys())
		Step.PASS:
			anchors["pass"] = host.pass_button
			_show("Pass turn", "Ordinary cards and discards end your action automatically. You can also pass without playing a card. The formations exchange fire as turns resolve. Choose a lane and keep fighting at your own pace.", anchors, ["pass"], _finish)

func _show(title: String, copy: String, anchors: Dictionary, allowed: Array, next: Callable = Callable()) -> void:
	for id in anchors:
		var control: Control = anchors[id]
		if not control.is_visible_in_tree() or not control.size.x > 0.0: return
		focus.register_target(id, control)
	var actions: Array[Dictionary] = []
	if next.is_valid(): actions.append({"text": "Got it", "run": next, "role": Holo.ActionRole.PRIMARY})
	actions.append({"text": "Skip Assault tutorial", "run": _finish})
	if focus.present({"targets": anchors.keys(), "allowed": allowed, "policy": Focus.Policy.RESTRICTED,
			"title": title, "rows": [{"text": copy}], "actions": actions, "outline": true,
			"opacity": 0.48, "descriptor_height": 250.0, "centered": true, "cancel": _finish}):
		if not allowed.is_empty():
			var first := focus.resolve(allowed[0])
			if first != null: first.grab_focus()
		else: focus._actions.get_child(0).grab_focus()

func passed() -> void:
	if step == Step.CARD: _advance(Step.PASS)
	elif step == Step.PASS: _finish()
