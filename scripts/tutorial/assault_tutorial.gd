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
			_show("Planetary Assault", "Clear three checkpoints per lane. Secure two to win, or clear all three for bonus rewards. Lose two to fail. Your forces are blue.", anchors, [], _advance.bind(Step.LANE))
		Step.LANE:
			for i in host.lane_buttons.size():
				if host.model.active_lane(i):
					anchors["lane_%d" % i] = host.lane_buttons[i]
			_show("Choose a lane", "Tap a lane to direct local orders. Its fill shows capture progress; bars and blue shield icons show Health and Armor.", anchors, anchors.keys())
		Step.CARD:
			for i in host.cards.size():
				if host.model.can_use("player", i, host.selected, false) and not host.model.is_global_order("player", i, false):
					anchors["card_%d" % i] = host.cards[i]
			var copy := "Play a highlighted card on the selected lane. Damage and repairs affect its formations; all lanes share resources and production."
			if anchors.is_empty():
				for i in host.cards.size():
					if host.model.can_use("player", i, host.selected, false):
						anchors["card_%d" % i] = host.cards[i]
				copy = "No local card is affordable. Play a shared order or pass until another local card is available."
				anchors["pass"] = host.pass_button
			_show("Play an order", copy, anchors, anchors.keys())
		Step.PASS:
			anchors["pass"] = host.pass_button
			_show("Pass turn", "Pass skips your action. After the enemy turn, both sides fire at once in open lanes. Choose Got it to keep your action.", anchors, ["pass"], _finish)

func _show(title: String, copy: String, anchors: Dictionary, allowed: Array, next: Callable = Callable()) -> void:
	for id in anchors:
		var control: Control = anchors[id]
		if not control.is_visible_in_tree() or not control.size.x > 0.0: return
		focus.register_target(id, control)
	var actions: Array[Dictionary] = []
	if next.is_valid(): actions.append({"text": "Got it", "run": next, "role": Holo.ActionRole.PRIMARY})
	actions.append({"text": "Skip Assault tutorial", "run": _finish})
	if focus.present({"targets": anchors.keys(), "allowed": allowed, "policy": Focus.Policy.RESTRICTED,
			"title": title, "rows": [{"text": copy}], "actions": actions, "outline": true, "tutorial": true,
			"opacity": 0.36, "descriptor_height": 250.0, "centered": true, "cancel": _finish}):
		if not allowed.is_empty():
			var first := focus.resolve(allowed[0])
			if first != null: first.grab_focus()
		else: focus._actions.get_child(0).grab_focus()

func passed() -> void:
	if step == Step.CARD: _advance(Step.PASS)
	elif step == Step.PASS: _finish()
