extends Node
## Scene adapter for authored lessons. Only the normal screens commit actions.
const Focus = preload("res://scripts/ui/focus_presentation.gd")
const Profile = preload("res://scripts/tutorial/tutorial_profile.gd")
const Lessons = preload("res://scripts/tutorial/tutorial_lessons.gd")
const GuidedBattle = preload("res://scripts/tutorial/guided_battle.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Reference = preload("res://scripts/ui/game_reference.gd")
const Evacuation = preload("res://scripts/expedition/evacuation_convoy.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const FIRST_NODE := "endeavour/materials"
const FIRST_CARD := "res://cards/12_laser_burst.tres"
const CONTEXT_COOLDOWN_MS := 22000
const MAP_STEPS := ["welcome", "mission", "ship", "hostiles", "homeworld", "poi", "intercept"]
const BATTLE_INTRO := ["turns", "victory_hull", "victory_emp", "victory_systems", "protection", "materials", "energy", "crew", "hand"]
const RECEIPT := ["rewards_salvage", "rewards_skills", "rewards_hull", "develop"]

var host: Control
var focus: Focus
var lesson := ""
var next_context_at := 0
var _watched_board: WeakRef
var _map_anchor: Control
var _graph_anchor: Control
var _finish_reviewed := false
var _contextually_seen: Dictionary = {}
var _unavailable_since := 0


func _ready() -> void:
	focus = Focus.new()
	add_child(focus)
	focus.layer = 170
	focus.covered = _covered
	Profile.events.changed.connect(_settings_changed)


func step() -> String:
	if not is_instance_valid(host) or host.state == null: return ""
	return str(host.state.guided.get("step", ""))


func reading_map() -> bool:
	return focus.active and not is_instance_valid(host.battle) and not host.transitioning


func prepare_contact(index: int) -> void:
	# The authored opening may encounter a different ship while travelling.
	# Commit the same tutorial target before calculating its assessment values.
	if not Profile.skipped() and step() in MAP_STEPS + ["briefing", "enter"]:
		host.state.guided.encounter = index


func permits_travel(index: int) -> bool:
	if Profile.skipped() or step() not in MAP_STEPS: return true
	return step() == "intercept" and index == host.state.guided.encounter


func _process(_delta: float) -> void:
	if host.state == null or host.state.guided.is_empty() or host.phase == host.Phase.EXITED: return
	var state: Resource = host.state
	if state.skills.completed_system >= 1 or state.system_number > 1: Profile.unlock_fleet()
	if Profile.skipped():
		if step() != "free": _settings_changed()
		return
	if _covered() or host.transitioning or host.homeworld_sequence.active:
		_hide()
		return
	var board: Control = host.battle
	if is_instance_valid(board):
		_update_battle(board)
		return
	_watched_board = null
	var current := step()
	if current in RECEIPT and state.guided.has("receipt"):
		_resume_receipt(current)
		return
	if current in RECEIPT or current in BATTLE_INTRO or current == "battle":
		if state.battles_won > 0: _set_step("skill_open")
		else: _set_step("enter" if host.view_kind == "preview" else "intercept")
		return
	if current in MAP_STEPS or current in ["briefing", "enter"]:
		_update_map(current)
	elif current != "free":
		_update_progression(current)
	else:
		_update_map_context()


func _covered() -> bool:
	if not is_instance_valid(host) or get_tree().paused: return true
	if is_instance_valid(host.ground_assault): return true
	var board: Control = host.battle
	var inspection := get_tree().root.get_node_or_null("CardInspection")
	if inspection != null and inspection.is_open(): return true
	if is_instance_valid(board):
		return (board.settings_button.popup.visible or board.settings_button.information.shade.visible
			or board.card_focus.focus.active or is_instance_valid(board.hud.tactical.source))
	return (host.settings_button.menu.shade.visible or host.strategic_overview.active or host.warzone_victory_banner.active
		or host.playtest_milestone.shade.visible or host.screen.confirmation.shade.visible
		or host.screen.resource_bar.overlay.shade.visible)


func _set_step(value: String) -> void:
	if value == step(): return
	host.state.guided.step = value
	_hide()
	if value == "free":
		Profile.finish_opening()
		next_context_at = Time.get_ticks_msec() + CONTEXT_COOLDOWN_MS
	_save()


func _save() -> void:
	if host.persistence_enabled and not host._save_progress(): host._show_save_error()


func _settings_changed() -> void:
	if not Profile.skipped() or step().is_empty(): return
	_hide()
	if is_instance_valid(host.battle):
		host.battle.card_focus.focus.dismiss(false)
		host.battle.refresh_display()
	elif step() in MAP_STEPS or step() in ["enter", "briefing"]:
		host.state.guided.encounter = -1
		if host.engagement.active(): host._reopen_engagement.call_deferred()
	if step() != "free": _set_step("free")


func _settings() -> void:
	_hide()
	var board: Control = host.battle
	if is_instance_valid(board): board.settings_button.menu.present()
	else: host.settings_button.menu.present()


func _skip() -> void:
	Profile.skip(true)


func _reference(topic: String) -> void:
	_complete_context(topic)
	var section := Reference.topic_for_lesson(topic)
	if is_instance_valid(host.battle): host.battle.settings_button.information.show_reference(section)
	else: host.screen.resource_bar.overlay.show_reference(section)


func _hide(restore_focus := false) -> void:
	if focus.active: focus.dismiss(false, restore_focus)
	lesson = ""


func _show(key: String, title: String, body: String, anchors: Dictionary,
		next: Callable = Callable(), allowed: Array = []) -> bool:
	# Pose anchors are updated every frame. Reopening the same step would
	# restart animation and reset keyboard or scroll position.
	if focus.active and lesson == key and focus.allowed == allowed: return true
	var targets: Array = []
	for id in anchors:
		var control: Control = anchors[id]
		if not is_instance_valid(control) or not control.is_visible_in_tree() or not control.size.x > 0:
			if id in allowed:
				_hide()
				return false
			continue
		targets.append(id)
		focus.register_target(id, control)
	var actions: Array[Dictionary] = []
	if next.is_valid(): actions.append({"text":"Next" if key.begins_with("opening.") else "Got it", "run":next, "role":Holo.ActionRole.PRIMARY})
	if key.begins_with("context."):
		actions.append({"text":"Game Reference", "run":_reference.bind(key.trim_prefix("context."))})
	else:
		actions.append({"text":"Settings", "run":_settings})
	actions.append({"text":"Skip Tutorial", "run":_skip})
	var options := {"targets":targets, "allowed":allowed, "policy":Focus.Policy.RESTRICTED,
		"title":title, "rows":[{"text":body}], "actions":actions, "outline":true, "tutorial":true, "opacity":0.36,
		"descriptor_height":265.0 if key.begins_with("opening.") else 285.0,
		"native_directional":["skills.canvas"] if "skills.canvas" in allowed else [],
		"cancel":next if key.begins_with("context.") and next.is_valid() else _settings}
	if not focus.present(options): return false
	lesson = key
	if allowed.size() > 0:
		var control := focus.resolve(allowed[0])
		if control != null and control.focus_mode != Control.FOCUS_NONE: control.grab_focus()
	elif next.is_valid():
		focus._actions.get_child(0).grab_focus()
	return true


func _opening(id: String, anchors: Dictionary = {}, allowed: Array = [], extra := "") -> void:
	var entry: Array = Lessons.OPENING[id]
	var next := Callable() if entry[2].is_empty() else _set_step.bind(entry[2])
	_show("opening." + id, entry[0], entry[1] + extra, anchors, next, allowed)


func _map_marker(index: int) -> Control:
	if not is_instance_valid(host.star_map): return null
	return host.star_map.markers.get(index)


func _closest_hostile() -> int:
	var map: Control = host.star_map
	if not is_instance_valid(map) or host.state.defense == null or not is_instance_valid(map.ship): return -1
	var distance := INF
	var closest := -1
	for unit in host.state.defense.units:
		var index: int = unit.encounter
		if unit.mothership or not host.state.defense.available(unit) or not map.objects.has(index): continue
		if not is_instance_valid(_map_marker(index)) or not _map_marker(index).is_visible_in_tree(): continue
		var separation: float = map.objects[index].position.distance_squared_to(map.ship.position)
		if separation < distance:
			distance = separation
			closest = index
	return closest


func _project(body: Node3D, radius: float) -> Control:
	var map: Control = host.star_map
	if not is_instance_valid(body) or not is_instance_valid(map) or not is_instance_valid(map.camera): return null
	if map.camera.is_position_behind(body.global_position): return null
	var point: Vector2 = map.camera.unproject_position(body.global_position)
	if not Rect2(Vector2.ZERO, map.size).has_point(point): return null
	if not is_instance_valid(_map_anchor) or _map_anchor.get_parent() != map:
		_map_anchor = Control.new()
		_map_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
		map.add_child(_map_anchor)
	_map_anchor.size = Vector2.ONE * radius * 2.0
	_map_anchor.position = point - Vector2.ONE * radius
	return _map_anchor


func _update_map(current: String) -> void:
	var map: Control = host.star_map
	if host.view_kind == "preview" and not host.inspecting:
		if current not in ["briefing", "enter"]:
			host.state.guided.encounter = host.map_destination if host.state.defense.contact < 0 else host.state.defense.contact
			_set_step("briefing")
			return
		var assessment: Control = host.engagement.panel if host.engagement.active() else null
		if is_instance_valid(assessment) and assessment.locked: return
		var enter: Control = assessment.enter if is_instance_valid(assessment) else host.screen.find_child("CombatEntry", true, false)
		if current == "briefing":
			var summary: Control = assessment.briefing_anchor() if is_instance_valid(assessment) else host.screen.contact_summary
			_opening(current, {"map.briefing":summary if is_instance_valid(summary) else host.screen.view})
		elif is_instance_valid(enter):
			_opening(current, {"map.enter":enter}, ["map.enter"])
		return
	if not is_instance_valid(map) or map.introducing or host.phase != host.Phase.OVERVIEW:
		_hide()
		return
	var index := _closest_hostile()
	match current:
		"ship": _opening(current, {"map.ship":_project(map.ship, 36)})
		"homeworld":
			_opening(current, {"map.homeworld":_project(map.planet_nodes.get(0), 54)},
				[], " Current world integrity is %d." % host.state.defense.integrity)
		"hostiles":
			var markers := {}
			for unit in host.state.defense.units:
				var marker := _map_marker(unit.encounter)
				if not unit.mothership and host.state.defense.available(unit) and is_instance_valid(marker):
					markers["map.hostile.%d" % unit.encounter] = marker
			_opening(current, markers)
		"poi":
			var marker: Control
			for i in host.state.encounters.size():
				if host.state.encounters[i].kind == "poi":
					marker = _map_marker(i)
					if is_instance_valid(marker) and marker.is_visible_in_tree(): break
			_opening(current, {"map.poi":marker})
		"intercept", "briefing", "enter":
			if current != "intercept": _set_step("intercept")
			elif index >= 0:
				_unavailable_since = 0
				if host.state.guided.encounter != index:
					host.state.guided.encounter = index
					_save()
				_opening("intercept", {"map.intercept":_map_marker(index)}, ["map.intercept"])
			else:
				_hide()
				# Give the restored camera time to project its markers before
				# treating the target as unavailable.
				var now := Time.get_ticks_msec()
				if _unavailable_since == 0: _unavailable_since = now
				elif now - _unavailable_since >= 3000:
					host.state.guided.encounter = -1
					_set_step("free")
		_:
			# The mothership is visible immediately in the current Starfront
			# opening. Explain it once, alongside the existing mission.
			var goal := " Defeat the mothership, then clear remaining threats to secure Starfront. Liberation is optional." if current == "mission" and host.state.defense.invasion != null else ""
			_opening(current, {"map.mission":host.screen.overview_hud.objective_panel}, [], goal)


func _update_battle(board: Control) -> void:
	if _watched_board == null or _watched_board.get_ref() != board:
		_watched_board = weakref(board)
		board.card_focus.guidance = _tactical_guidance
	var current := step()
	if current == "free":
		_update_combat_context(board)
		return
	if not board.winner.is_empty():
		if board.winner != "player" or not board.result_recorded:
			_hide()
			return
		_receipt(board)
		return
	if not board.card_input_ready():
		_hide()
		return
	if current in ["enter", "briefing"] or current in MAP_STEPS:
		_set_step("turns")
		return
	if current == "battle":
		var slot := GuidedBattle.expected_slot(board)
		if slot >= 0:
			var entry: Array = Lessons.BATTLE[slot]
			var source: Control = board.get_node(board.card_slots[slot])
			var detail := _combat_details(board, slot)
			var instruction: String = Lessons.BATTLE_TACTICAL[slot] if _tactical_selection() else entry[1]
			var anchors := {"combat.card":source}
			var allowed := ["combat.card"]
			if slot == 4 and not _tactical_selection():
				# The streamlined hand has a dedicated Discard command.
				# Enter recovery mode before offering the actual card.
				var discard: Control = board.get_node_or_null("DiscardMode")
				if is_instance_valid(discard) and discard.is_visible_in_tree():
					if not board.discard_mode:
						anchors = {"combat.discard":discard}
						allowed = ["combat.discard"]
					else:
						instruction = "Tap Torpedo Salvo to recover Crew, draw a replacement and end your turn."
						anchors["combat.discard"] = discard
						allowed.append("combat.discard")
				else:
					anchors["combat.discard"] = source.get_node("DiscardButton")
					allowed = ["combat.discard"]
					instruction = "Tap the card’s Discard footer to gain Crew, draw a replacement and end your turn."
			_show("opening.card.%d" % slot, entry[0], instruction + detail, anchors, Callable(), allowed)
		elif not _finish_reviewed:
			_show("opening.finish", "Finish the battle",
				"Choose an affordable attack that will finish the enemy.",
				{"combat.enemy_hull":board.get_node("EnemyHullLabel")}, func(): _finish_reviewed = true; _hide(true))
		else:
			_hide()
		return
	var targets := {}
	match current:
		"turns": targets["combat.turn"] = board.hud.header.turn
		"victory_hull": targets["combat.enemy_hull"] = board.get_node("EnemyHullLabel")
		"victory_emp": targets["combat.emp"] = board.get_node("FTLPanel")
		"victory_systems":
			for i in range(1, 4): targets["combat.enemy_production.%d" % i] = board.get_node("EnemyResource%d/ProductionBadge" % i)
		"protection":
			for label in ["PlayerHullLabel","PlayerShieldsLabel","EnemyHullLabel","EnemyShieldsLabel"]:
				targets["combat." + label] = board.get_node(label)
		"materials", "energy", "crew":
			var family := ["materials", "energy", "crew"].find(current)
			targets["combat." + current] = board.get_node("PlayerResource%d" % (family + 1))
		"hand":
			for i in board.card_slots.size(): targets["combat.hand.%d" % i] = board.get_node(board.card_slots[i])
	if current in BATTLE_INTRO:
		var extra := ""
		if current == "hand":
			extra = " Select a card to review, then choose Play or Discard." if _tactical_selection() else " Hold to preview or inspect safely. Close the preview and tap once to play."
		elif current in ["materials", "energy", "crew"]:
			var index := ["materials", "energy", "crew"].find(current)
			extra = " %d stored and %+d per turn." % [board.get("player_" + current),
				board.get("player_" + ["synthesizer", "reactor", "quarters"][index])]
		_opening(current, targets, [], extra)


func _tactical_selection() -> bool:
	return Preferences.card_interaction() == Preferences.CardInteraction.TACTICAL_SELECTION


func _combat_details(board: Control, slot: int) -> String:
	match slot:
		1: return " The enemy now has %d Shields and %d Hull after your first attack." % [board.enemy_shields, board.enemy_hull]
		2: return " You have %d/%d Hull remaining." % [board.player_hull, board.player_hull_capacity]
		4: return " Your Reactor now supplies %d Energy each normal turn." % board.player_reactor
	return ""


func _tactical_guidance(slot: int) -> Dictionary:
	var board: Control = host.battle
	if not is_instance_valid(board) or Profile.skipped(): return {}
	if step() == "free" and lesson == "context.trap" and board.hand.cards[slot].effects.has("trap"):
		_complete_context("trap")
		return {"instruction":Lessons.CONTEXT.trap[1]}
	if step() != "battle" or GuidedBattle.expected_slot(board) != slot: return {}
	_hide()
	return {"instruction":Lessons.BATTLE_TACTICAL[slot], "discard":slot == 4, "skip":_skip, "settings":_settings}


func _receipt(board: Control) -> void:
	var result = board.get_node("MatchResult")
	if not result.started or result.running:
		_hide()
		return
	var current := step()
	if current not in RECEIPT:
		host.state.guided.receipt = {"salvage":result.summary.earned, "skills":result.summary.skill_points, "hull":result.summary.hull}
		_set_step("rewards_salvage")
		return
	if current == "develop":
		if is_instance_valid(result.develop_button):
			_opening(current, {"receipt.develop":result.develop_button}, ["receipt.develop"])
		else:
			_opening(current, {"receipt.continue":result.get_node("Panel/Continue")}, ["receipt.continue"])
		return
	var caption: String = {"rewards_salvage":"Salvage earned","rewards_skills":"Skill Points earned","rewards_hull":"Hull remaining"}[current]
	for value in result.values:
		if value.caption.text != caption: continue
		_opening(current, {"receipt.reward":value.column}, [], " %s this battle." % value.node.text)
		return
	_set_step(Lessons.OPENING[current][2])


func _resume_receipt(current: String) -> void:
	var saved: Dictionary = host.state.guided.receipt
	if current == "develop":
		if host.command_center.shade.visible: _set_step("skill_open")
		else: _opening(current, {"map.skills":host.screen.skill_button}, ["map.skills"])
		return
	var key: String = {"rewards_salvage":"salvage", "rewards_skills":"skills", "rewards_hull":"hull"}[current]
	if key == "skills" and saved.skills == 0:
		_set_step("rewards_hull")
	else:
		_opening(current, {"map.receipt":host.screen.overview_hud.metagame}, [], " %s %d." % [{"salvage":"Salvage earned", "skills":"Skill Points earned", "hull":"Hull remaining"}[key], saved[key]])


func _skill_anchor(id: String) -> Control:
	var canvas: Control = host.skill_grid.canvas
	var point: Vector2
	if canvas.region.is_empty(): point = canvas._overview_point(id)
	else: point = canvas._point(host.State.SkillGraph.nodes()[id])
	if not is_instance_valid(_graph_anchor):
		_graph_anchor = Control.new()
		_graph_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
		canvas.add_child(_graph_anchor)
	var extent := Vector2(clampf(canvas.size.x * 0.28, 102, 210), clampf(canvas.size.y * 0.16, 43, 74)) if canvas.region.is_empty() else Vector2.ONE * 54.0
	_graph_anchor.position = point - extent * 0.5
	_graph_anchor.size = extent
	return _graph_anchor


func _update_progression(current: String) -> void:
	var screen = host.skill_grid
	var archive = host.current_deck_viewer
	var state: Resource = host.state
	var center = host.command_center
	match current:
		"skill_open", "skill_region", "skill_node", "skill_buy", "skill_done":
			if not screen.shade.visible:
				if current == "skill_done" and not state.skills.purchased.is_empty(): _set_step("archive")
				elif center.shade.visible:
					_show("opening.engineering", "Engineering", "Select Engineering.",
						{"command_center.engineering":center.tabs[1]}, Callable(), ["command_center.engineering"])
				else:
					_show("opening.open_skills", "Develop Ship", "Open Command Center.",
						{"map.skills":host.screen.skill_button}, Callable(), ["map.skills"])
				return
			if not state.skills.purchased.is_empty() and current != "skill_done":
				_set_step("skill_done")
				return
			match current:
				"skill_open": _opening(current, {"command_center.skill_points":center.tabs[1]})
				"skill_region":
					if screen.region == "endeavour": _set_step("skill_node")
					elif not screen.region.is_empty():
						_show("opening.skill_overview", "Fleet Command", "Return to the overview, then select Fleet Command.",
							{"skills.overview":screen.overview_button}, Callable(), ["skills.overview"])
					else: _opening(current, {"skills.region":_skill_anchor("endeavour"), "skills.canvas":screen.canvas}, ["skills.canvas"])
				"skill_node", "skill_buy":
					if screen.region != "endeavour":
						_set_step("skill_region")
					elif screen.selected_id == FIRST_NODE:
						if current == "skill_node": _set_step("skill_buy")
						else:
							var purchase: Control = screen.details.get_node_or_null("PurchaseNode")
							if is_instance_valid(purchase): _opening(current, {"skills.purchase":purchase}, ["skills.purchase"])
					else:
						_opening("skill_node", {"skills.node":_skill_anchor(FIRST_NODE), "skills.canvas":screen.canvas}, ["skills.canvas"])
				"skill_done":
					_opening(current, {"command_center.archive":center.tabs[2]}, ["command_center.archive"])
		"archive":
			if archive.shade.visible:
				_set_step("upgrade")
			elif center.shade.visible: _opening(current, {"command_center.archive":center.tabs[2]}, ["command_center.archive"])
			else: _opening(current, {"command_center.open":host.screen.skill_button}, ["command_center.open"])
		"upgrade":
			if state.upgraded_cards.has(FIRST_CARD):
				_set_step("upgrade_done")
			elif not archive.shade.visible:
				_set_step("archive")
			elif archive.workspace.active and archive.current_card != null and archive.current_card.identity_key() == FIRST_CARD:
				_opening(current, {"archive.purchase":archive.upgrade_button}, ["archive.purchase"])
			else:
				for portrait in archive.gallery.grid.get_children():
					if portrait.card_data.identity_key() != FIRST_CARD: continue
					var scroll: ScrollContainer = archive.gallery.scroll
					var card_center: Vector2 = portrait.get_global_rect().get_center()
					var visible_cards := scroll.get_global_rect()
					if not visible_cards.has_point(card_center):
						scroll.set_deferred("scroll_vertical", scroll.scroll_vertical + roundi(card_center.y - visible_cards.get_center().y))
						_hide()
						return
					_opening(current, {"archive.card":portrait}, ["archive.card"])
					break
		"upgrade_done":
			if not archive.shade.visible: _set_step("ready")
			elif archive.upgrade_returning:
				_hide()
			elif archive.workspace.active:
				_opening(current, {"archive.done":archive.done_button}, ["archive.done"])
			else: _opening(current, {"archive.return":center.return_button}, ["archive.return"])
		"ready":
			_opening(current, {"map.progression":host.screen.skill_button})


func _offer(id: String, anchor: Control, extra := "", allowed := false, variant := "") -> bool:
	var key := id if variant.is_empty() else id + "." + variant
	if Profile.seen(key) or _contextually_seen.has(key) or not is_instance_valid(anchor) or not anchor.is_visible_in_tree():
		return false
	var entry: Array = Lessons.CONTEXT[id]
	return _show("context." + key, entry[0], entry[1] + extra, {"context.target":anchor},
		_complete_context.bind(key), ["context.target"] if allowed else [])


func _complete_context(id: String) -> void:
	_contextually_seen[id] = true
	Profile.complete(id)
	next_context_at = Time.get_ticks_msec() + CONTEXT_COOLDOWN_MS
	_hide(true)


# Choose only a visible, actionable occupied planet. Historical or completed
# Starfront sectors have no invasion guidance.
func _occupied_planet_hint_target() -> Control:
	var state: Resource = host.state
	var invasion: RefCounted = state.defense.invasion
	if invasion == null or state.defense.complete: return null
	for key in invasion.planets:
		var index := int(key)
		if not invasion.can_assault(index) or not state.can_visit(index): continue
		var marker := _map_marker(index)
		if is_instance_valid(marker) and marker.is_visible_in_tree() and marker.size.x > 0.0:
			return marker
	return null


func _update_map_context() -> void:
	if host.phase in [host.Phase.TRAVELING, host.Phase.RESOLVING, host.Phase.FTL, host.Phase.INTRO]:
		_hide()
		return
	var state: Resource = host.state
	var screen = host.screen
	var archive = host.current_deck_viewer
	var grid = host.skill_grid
	if Time.get_ticks_msec() < next_context_at: return
	if host.view_kind == "major_boon":
		if state.system_number == 1 and Profile.fleet_unlocked() and _offer("fleet", screen.view): return
		_offer("boon", screen.view)
		return
	if archive.shade.visible:
		if archive.swap_list.visible and _offer("capacity", archive.swap_list): return
		if archive.current_card != null and archive.current_card.tier > 1 and _offer("tier", archive.selection): return
		if state.owned_cards().size() > state.ship().starting_cards.size() and _offer("acquisition", archive.gallery): return
	elif grid.shade.visible:
		if grid.region == "universal" and _offer("universal", grid.canvas): return
		if state.skills.pending_disciplines > 0 and _offer("discipline", host.command_center.tabs[1] if grid.embedded else grid.counters): return
	elif host.command_center.shade.visible:
		_hide()
		return
	elif host.card_management.shade.visible:
		var mode: String = host._arsenal_mode
		if mode == "random" and _offer("arsenal", host.card_management.context): return
		if mode == "merchant" and _offer("merchant", host.card_management.gallery): return
	elif host.inspecting or host.view_kind in ["preview", "poi"]:
		if host.view_kind == "preview" and host.map_destination >= 0:
			var modifier: int = state.preview_modifier(host.map_destination)
			if modifier > 0 and _offer("modifier", screen.view, " " + state.Modifiers.description(modifier), false, str(modifier)): return
		elif host.view_kind == "poi":
			if is_instance_valid(host.outpost_screen):
				if state.is_warzone() and _offer("fleet_logistics", host.outpost_screen): return
				if _offer("station", host.outpost_screen): return
				if not host.inspecting and is_instance_valid(host.outpost_screen.turret_offer) and _offer("installation", host.outpost_screen.turret_offer): return
				var shield: int = state.station_progression_price("shield")
				if shield >= 0 and _offer("preparation", host.outpost_screen,
						" Shield Preparation currently costs %d Salvage." % shield): return
			elif state.is_warzone():
				var index: int = host.selected_encounter
				if state.warzone.is_lattice() and not state.warzone_objective(index).is_empty():
					var site := index - int(state.Warzone.HOSTILE_GROUPS)
					var operation: RefCounted = state.warzone
					if not host.inspecting and host._capture_hold_block(index).is_empty() and _offer("capture", screen.view): return
					var offers: Array[Dictionary] = state.warzone_station_services(index)
					if not offers.is_empty() and _offer("fleet_preparations", screen.view): return
					var operations: Array[Dictionary] = operation.operations(site, state.salvage)
					if not operations.is_empty() and _offer("facility_operation", screen.view): return
			elif _offer("poi", screen.view): return
	elif host.view_kind == "system":
		if state.is_defense():
			var overview: Control = screen.overview_hud
			for key in state.defense.missiles.active:
				var marker: Control = _map_marker(int(key))
				if _offer("missile", marker): return
			if state.defense.integrity < state.defense.tuning.base_integrity and _offer("homeworld_damage", overview.metagame,
					" World integrity is %d/%d." % [state.defense.integrity, state.defense.tuning.base_integrity]): return
			if state.defense.invasion != null and not state.defense.mothership_destroyed() and not state.defense.complete:
				if state.defense.invasion.all_liberated():
					if _offer("orbital_superiority", overview.pressure_value): return
				elif _offer("occupied_planet", _occupied_planet_hint_target()): return
			if state.defense.invasion == null and state.defense.reinforcements_spawned > 0 and _offer("reinforcements", overview.pressure_bar): return
			if state.defense.invasion == null and state.defense.pressure >= 20 and _offer("pressure", overview.pressure_bar,
					" The mothership is revealed at %.0f pressure and advances at %.0f." % [state.defense.reveal_threshold(), state.defense.tuning.pressure_maximum]): return
			if is_instance_valid(host.turret_button) and _offer("installation", host.turret_button): return
			if is_instance_valid(host.decoy_button) and _offer("decoy", host.decoy_button): return
			if _offer("convoy", _map_marker(Evacuation.MARKER)): return
		elif state.is_warzone():
			if _warzone_context(state.warzone): return
		if is_instance_valid(host.star_map) and _offer("hazard", host.star_map.storm_legend): return
		if state.battles_won > 0 and _offer("time", screen.overview_hud.metagame): return
	_hide()


func _warzone_context(operation: RefCounted) -> bool:
	var overview: Control = host.screen.overview_hud
	var map: Control = host.star_map
	if not is_instance_valid(map): return false
	if _offer("warzone", overview.warzone_mission): return true
	if operation.is_lattice():
		for site in operation.capture_cutoffs:
			if operation.capture_cutoffs[site].side != "allied": continue
			if _offer("supply_cut", overview.lattice_button, " Interrupted at %s." % operation.objective_name(site)): return true
		if operation.reserve_launched.has(operation.HOSTILE_RESERVE):
			var reserve: Dictionary = operation.fleet_at(operation.HOSTILE_RESERVE)
			if operation.active(reserve) and _offer("hostile_reserve", _map_marker(operation.encounter_for_fleet(reserve))): return true
	if _offer("warzone_ship", _project(map.ship, 36)): return true
	for fleet in operation.fleets:
		if fleet.side == "allied":
			var marker := _map_marker(map.WARZONE_ALLY_MARKER_BASE + int(fleet.id))
			if operation.active(fleet):
				if _offer("warzone_allied", marker): return true
				if fleet.engaged >= 0 and _offer("allied_engagement", marker): return true
			elif _offer("allied_losses", overview.warzone_summary): return true
		elif operation.active(fleet) and _offer("warzone_hostile", _map_marker(operation.encounter_for_fleet(fleet))):
			return true
	for index in host.state.encounters.size():
		if not host.state.warzone_objective(index).is_empty() and host.state.can_visit(index):
			if _offer("warzone_facility", _map_marker(index)): return true
	if _offer("lattice", overview.lattice_button): return true
	if operation.is_lattice() and operation.final_command >= 0 and _offer("warzone_final", overview.warzone_mission): return true
	if operation.is_lattice() and not operation.economy.captures.allied.is_empty() and _offer("warzone_economy", overview.war_effort_bar): return true
	return _offer("war_effort", overview.war_effort_bar)


func _update_combat_context(board: Control) -> void:
	if lesson == "context.allocation" and board.allocation_popup.shade.visible:
		_complete_context("allocation")
	if is_instance_valid(board.tactic_picker) and board.tactic_picker.shade.visible and not Profile.seen("target"):
		var actions := {"combat.cancel":board.tactic_picker.close}
		for control in board.tactic_picker.extra.find_children("*", "Button", true, false):
			actions["combat.target.%d" % control.get_instance_id()] = control
		_show("context.target", "Choose a replacement", Lessons.CONTEXT.replace[1], actions,
			_complete_context.bind("target"), actions.keys())
		return
	if not board.card_input_ready() or board.allocation_popup.shade.visible:
		_hide()
		return
	if Time.get_ticks_msec() < next_context_at: return
	if board.systems_failure.remaining.player >= 0 or board.systems_failure.remaining.enemy >= 0:
		if _offer("failure", board.hud.header.turn): return
	if board.progression_actions.beam == board.ProgressionActions.Beam.CHARGING and _offer("charge", board.beam_notice): return
	if board.ftl.can_warp():
		var consequence := " Escaping forfeits destruction Salvage."
		if host.state.is_defense():
			consequence = " Disable the fighter for recovery Salvage instead of destruction rewards."
			if host.state.defense.unit_for(host.state.active_battle).get("mothership", false):
				consequence = " Disable the mothership to stop launches. Clear any threats still on the map."
		if _offer("emp", board.get_node("FTLPanel"), consequence): return
	if not board.ship_snapshot("enemy").get("armed_trap", {}).is_empty() and _offer("enemy_trap", board.hud.header.enemy_trap): return
	if board.get_meta("confirmed_trap_reaction", false) and _offer("trap_reaction", board.hud.header.turn): return
	if board.turn_number >= 3 and _offer("allocation", board.allocation_button,
			" Matching draws receive %.1f× relative weight." % board.allocation_settings.matching_draw_weight, true): return
	for slot in board.hand.cards.size():
		var card: Resource = board.hand.cards[slot]
		if card == null: continue
		var view: Control = board.get_node(board.card_slots[slot])
		var effects: Dictionary = card.effects
		for effect in ["trap", "persistent", "pierce", "break_shields", "hand_tactic"]:
			if not effects.has(effect): continue
			var id: String = {"pierce":"pierce","break_shields":"strip","hand_tactic":effects.get("hand_tactic", {}).get("kind", "")}.get(effect, effect)
			var can_review := id == "trap" and Preferences.card_interaction() == Preferences.CardInteraction.TACTICAL_SELECTION
			if Lessons.CONTEXT.has(id) and _offer(id, view, "", can_review): return
	var player: Dictionary = board.ship_snapshot("player")
	if (player.has("active_effects") or player.has("skill_passives")) and _offer("effects", board.hud.header.player_info): return
	_hide()
