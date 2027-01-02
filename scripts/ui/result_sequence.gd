extends Control

signal develop_requested

const BattleResult = preload("res://scripts/combat/battle_result.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const SystemGlyph = preload("res://scripts/ui/holographic/system_glyph.gd")
const HoloMotion = preload("res://scripts/ui/holographic/motion.gd")
## Presentation only. All amounts are snapshots of already-committed results.
@export_range(0.1, 2.0) var title_fade_duration: float = 0.32
@export_range(0.1, 3.0) var title_move_duration: float = 0.42
@export_range(0.05, 1.0) var line_fade_duration: float = 0.24
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Effects = preload("res://scripts/visual/visual_effects.gd")
const SETTINGS = preload("res://resources/visual/alpha_visual_settings.tres")
const FONT = preload("res://assets/fonts/emoji_ui.tres")
const REVEAL_SECONDS := 1.55
var started := false
var running := false
var animation: Tween
var banner: Label
var identity_icon: Label
var lines: VBoxContainer
var subtitle: Label
var rewards: GridContainer
var details_button: Button
var bonus_panel: VBoxContainer
var bonus_caption: Label
var bonus_tiles: Array[Dictionary] = []
var develop_button: Button
var skip_button: Button
var details_overlay: CanvasLayer
var summary: Dictionary = {}
var values: Array = []
var controls: Array[Control] = []
var animated: Array[Control] = []
var disabled_states: Dictionary = {}
var fit_queued := false
var burst: ResultBurst
var mothership_panel: Panel
var command_seal: CommandSeal
var ship_name: Label
var command_status: Label
var title_progress := 0.0:
	set(value):
		title_progress = value
		position_title()

# Cheap UI geometry, no particle emitters, textures, lights or gameplay RNG.
# EMP uses electronic arcs rather than destruction/explosion imagery.
class ResultBurst extends Control:
	var accent := Color.CYAN
	var electronic := false
	var victory := true
	var progress := 0.0:
		set(value):
			progress = value
			queue_redraw()
	func _draw() -> void:
		var center := Vector2(size.x*0.5,size.y*0.14+36)
		var radius := lerpf(28, minf(190,size.x*0.24),progress)
		var color := accent
		color.a = sin(progress*PI)*(0.26 if victory else 0.10)
		draw_arc(center,radius,0,TAU,64,color,2.0,true)
		if electronic:
			draw_arc(center,radius*0.72,progress*TAU,progress*TAU+PI*1.3,48,color,3.0,true)
		elif victory:
			for i in range(24):
				var direction := Vector2.from_angle(TAU*i/24.0)
				draw_line(center+direction*(radius+6),center+direction*(radius+lerpf(24,4,progress)),color,2.0,true)

# Same restrained ring-to-confirmed-cyan language as the liberation receipt.
# A command seal is symbolic: the actual defeated vessel is named beneath it.
# No viewport, real-time background shader or gameplay randomness.
class CommandSeal extends Control:
	var progress := 0.0:
		set(value):
			progress = value
			queue_redraw()
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)
	func _draw() -> void:
		var center := size * 0.5
		var r := minf(size.x, size.y) * 0.40
		var ink := Color("ff817c").lerp(Color("7fe5e6"), smoothstep(0.10, 0.68, progress))
		draw_circle(center, r, Color(ink, 0.055), true, -1.0, true)
		draw_arc(center, r * 0.81, 0, TAU, 96, Color(ink, 0.22), 1.0, true)
		for index in 4:
			var start := -PI/2 + float(index) * TAU/4
			draw_arc(center, r, start + 0.10, start + TAU/4 - 0.10, 36, ink, 2.4, true)
		for index in 32:
			var ray := Vector2.from_angle(float(index) * TAU/32)
			draw_line(center + ray * (r + 3), center + ray * (r + (10 if index % 4 == 0 else 6)), Color(ink, 0.54), 1.0, true)
		var pulse := r * lerpf(0.60, 1.14, progress)
		draw_arc(center, pulse, 0.0, TAU, 72, Color(ink, sin(progress * PI) * 0.45), 2.0, true)
		# Telegraph a closed command target turning into a confirmation stamp.
		var mark := PackedVector2Array([center + Vector2(-0.31, 0.01) * r,
			center + Vector2(-0.10, 0.24) * r, center + Vector2(0.36, -0.28) * r])
		if progress > 0.35:
			draw_polyline(mark, Color(ink, smoothstep(0.35, 0.70, progress)), maxf(2.4, r * 0.045), true)
		else:
			draw_arc(center, r * 0.35, 0, TAU, 32, ink, 2.0, true)


func set_summary(data: Dictionary) -> void:
	if started: return
	var cause := "Enemy Destroyed"
	var symbol := "⚔"
	if data.escaped_by_ftl:
		cause = "Enemy neutralized · allied recovery" if data.defense_recovery else "Enemy neutralized"
		symbol = "⚡"
	elif data.result_cause == "systems_failure":
		cause = "Enemy Systems Disabled"
		symbol = "⏻"
	if data.winner != "player":
		cause = "Both ships lost" if data.winner == "draw" else "Your vessel was lost"
		symbol = "◇"
	if data.get("mothership_destroyed", false):
		cause = "Mothership neutralized · allied recovery" if data.escaped_by_ftl else ("Mothership Systems Disabled" if data.result_cause == "systems_failure" else "Mothership Destroyed")
		if not data.escaped_by_ftl: symbol = "✦"
	if data.winner == "player" and data.get("homeworld_lost", false):
		cause = "Battle won, but the Homeworld fell. Expedition lost."
	elif data.get("mothership_destroyed", false) and not data.system_secured:
		var method := "EMP Pulse" if data.escaped_by_ftl else ("Systems Failure" if data.result_cause == "systems_failure" else "Hull destroyed")
		cause = method + " · Clear remaining threats to unlock FTL."
	var intervention: String = data.get("strategic_summary", "")
	if not intervention.is_empty():
		cause += "\n" + intervention.get_slice("\n", 1)
	summary = {"cause":cause,"symbol":symbol,"emp":bool(data.escaped_by_ftl),"victory":data.winner == "player",
		"earned":int(data.get("salvage_earned",0)),"balance":int(data.salvage),
		"starting_hull":int(data.get("starting_player_hull",data.player.hull)),
		"hull":int(data.result_hull if data.result_recorded else data.player.hull),"battles":int(data.battles_won),
		"upgrades":int(data.get("upgrades_available",0)), "upgrades_earned":int(data.get("card_upgrades_earned",0)),
		"skill_points":int(data.get("skill_points_earned",0)), "skills_available":int(data.get("skill_points_available",0)),
		"can_develop":bool(data.get("can_develop",false)), "details":data.rewards_text,
		"resource_bonus":int(data.get("resource_bonus_earned",0)), "shield_bonus":int(data.get("shield_bonus_earned",0)),
		"recorded":bool(data.result_recorded),
		"mothership":bool(data.get("mothership_destroyed", false)) and data.winner == "player" and not data.get("homeworld_lost", false),
		"boss_name":str(data.get("enemy_name", "Mothership")),
		"command_collapse":bool(data.get("command_collapse", false)),
		"system_secured":bool(data.system_secured), "result_cause":str(data.result_cause)}

func label(text: String, font_size: int) -> Label:
	var node := Label.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.minimum_size_changed.connect(queue_fit)
	node.text = text
	node.add_theme_font_override("font",FONT)
	node.add_theme_font_size_override("font_size",font_size)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return node

# HUD refresh schedules play deferred. Continuation can detach the board or
# queue an ancestor for deletion before that callback runs. Never construct a
# reveal, tween or focus owner for an expired presentation.
func _can_present() -> bool:
	if not is_inside_tree(): return false
	var source: Node = self
	while source != null:
		if source.is_queued_for_deletion(): return false
		source = source.get_parent()
	return true

func play() -> void:
	if started or not visible or not summary.get("recorded",false) or not _can_present(): return
	started = true
	running = true
	var lead := 0.52 if summary.victory and not summary.emp else 0.0
	$Shade.color.a = 0.0 if lead > 0 else 0.9
	var panel: Control = $Panel
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	for path in ["Title","Details","Rewards","BattlesWon"]:
		panel.get_node(path).modulate.a = 0.0
		panel.get_node(path).mouse_filter = Control.MOUSE_FILTER_IGNORE
	burst = ResultBurst.new()
	burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	burst.accent = Color("77ddff") if summary.emp else $Panel/Title.get_theme_color("font_color")
	burst.electronic = summary.emp
	burst.victory = summary.victory
	add_child(burst)
	burst.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if summary.get("mothership", false):
		# Keep the regular battlefield finish and the existing result actions.
		burst.hide()
		_build_mothership_frame()
	var heading_text: String = $Panel/Title.text
	if is_instance_valid(mothership_panel):
		heading_text = "MOTHERSHIP DISABLED" if summary.emp or summary.result_cause == "systems_failure" else "MOTHERSHIP DESTROYED"
	banner = label(heading_text,56)
	banner.add_theme_color_override("font_color",burst.accent)
	banner.name = "ResultBanner"
	add_child(banner)
	identity_icon = label(summary.symbol,30)
	identity_icon.add_theme_color_override("font_color",burst.accent)
	add_child(identity_icon)
	subtitle = label(summary.cause,20 if str(summary.cause).contains("\n") else 24)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(subtitle)
	if is_instance_valid(mothership_panel):
		var method := "EMP pulse" if summary.emp else ("Systems failure" if summary.result_cause == "systems_failure" else "Hull destroyed")
		subtitle.text = method.to_upper()
	rewards = GridContainer.new()
	rewards.columns = 4
	rewards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rewards.minimum_size_changed.connect(queue_fit)
	rewards.add_theme_constant_override("h_separation",12)
	rewards.add_theme_constant_override("v_separation",8)
	add_child(rewards)
	var entries := [["⚔","Battles won","battles",false]]
	if summary.victory:
		entries = [["🪨","Salvage earned","earned",true],["❤️","Hull remaining","hull",false]]
		if summary.skill_points > 0: entries.insert(1, ["✦","Skill Points earned","skill_points",true])
		if summary.upgrades_earned > 0: entries.insert(1, ["✦","Card upgrades earned","upgrades_earned",true])
		elif summary.upgrades > 0: entries.insert(1, ["✦","Card upgrades available","upgrades",false])
		if is_instance_valid(mothership_panel):
			entries = entries.filter(func(entry): return entry[2] == "hull" or int(summary.get(entry[2], 0)) > 0)
	for entry in entries:
		var tile := PanelContainer.new()
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tint := Holo.DEFAULT.edge if summary.victory else burst.accent
		match entry[2]:
			"earned", "skill_points", "upgrades", "upgrades_earned": tint = Holo.DEFAULT.reward
			"hull": tint = Holo.DEFAULT.hull
		tile.add_theme_stylebox_override("panel", Holo.instrument_frame(tint, 0.38, 6.0) if is_instance_valid(mothership_panel) else StyleBoxEmpty.new())
		rewards.add_child(tile)
		var column := VBoxContainer.new()
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_theme_constant_override("separation", 0)
		tile.add_child(column)
		var glyph := SystemGlyph.new()
		glyph.kind = {"earned":"salvage","hull":"hull","skill_points":"skills","upgrades":"card_upgrade","upgrades_earned":"card_upgrade","battles":"offense"}.get(entry[2],"card_upgrade")
		glyph.ink = tint
		glyph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var icon: Control = glyph
		column.add_child(icon)
		var value := label("0",34)
		column.add_child(value)
		var caption := label(entry[1],18)
		column.add_child(caption)
		if entry[2] == "upgrades" and summary.upgrades > 0:
			for item in [value,caption]: item.add_theme_color_override("font_color",SETTINGS.victory_accent_color)
		var hull_count: bool = summary.victory and entry[2] == "hull"
		var initial := int(summary.starting_hull) if hull_count else 0
		display_count(initial,value,entry[3])
		values.append({"initial":initial,"duration":0.86 if hull_count else 0.52,"node":value,"icon":icon,"column":tile,"caption":caption,"target":int(summary.get(entry[2],0)),"earned":entry[3]})
		animated.append(tile)
	if summary.victory and (summary.resource_bonus > 0 or summary.shield_bonus > 0):
		_build_bonus_receipt()
	if summary.can_develop:
		develop_button = Button.new()
		develop_button.text = "Command Center" if summary.victory else "Develop Ship"
		develop_button.custom_minimum_size = Vector2(160,44)
		Holo.action(develop_button)
		HoloMotion.bind_button(develop_button)
		add_child(develop_button)
		develop_button.pressed.connect(develop_requested.emit)
	skip_button = Button.new()
	skip_button.text = "Skip Animation"
	skip_button.custom_minimum_size = Vector2(160,44)
	skip_button.focus_mode = Control.FOCUS_ALL
	Holo.action(skip_button)
	HoloMotion.bind_button(skip_button)
	add_child(skip_button)
	skip_button.pressed.connect(skip)
	for path in ["NextEncounter","Continue","Configure"]:
		var node: Control = panel.get_node(path)
		if not node.visible: continue
		controls.append(node)
		if node is Button:
			Holo.action(node, burst.accent, path != "Configure")
			HoloMotion.bind_button(node)
			disabled_states[node] = node.disabled
			node.disabled = true
			animated.append(node)
		else:
			node.mouse_filter = Control.MOUSE_FILTER_IGNORE
			animated.append(node)
	if is_instance_valid(develop_button):
		disabled_states[develop_button] = false
		develop_button.disabled = true
		animated.append(develop_button)
	animated.append_array([banner,identity_icon,subtitle])
	if is_instance_valid(mothership_panel):
		animated.append_array([mothership_panel, ship_name, command_status])
		identity_icon.hide()
	if is_instance_valid(lines): animated.append(lines)
	fit()
	resized.connect(queue_fit)
	for node in animated: node.modulate.a = 0.0
	banner.scale = Vector2.ONE*1.22
	animation = create_tween().set_parallel(true)
	animation.tween_callback(Effects.reveal.bind(banner,SETTINGS,title_fade_duration,1.22))
	if lead > 0:
		animation.tween_property($Shade, "color:a", 0.9, 0.35).set_delay(lead)
	animation.tween_property(self,"title_progress",1.0,title_move_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(lead)
	animation.tween_property(burst,"progress",1.0,0.7)
	if is_instance_valid(mothership_panel):
		animation.tween_property(mothership_panel, "modulate:a", 1.0, 0.36).set_delay(lead)
		animation.tween_property(command_seal, "progress", 1.0, 1.15).set_delay(lead)
		animation.tween_property(ship_name, "modulate:a", 1.0, 0.36).set_delay(0.18 + lead)
		animation.tween_property(command_status, "modulate:a", 1.0, 0.48).set_delay(0.80 + lead)
	animation.tween_callback(Effects.reveal.bind(identity_icon,SETTINGS,line_fade_duration,0.7)).set_delay(0.20 + lead)
	animation.tween_callback(Effects.reveal.bind(subtitle,SETTINGS,line_fade_duration,0.96)).set_delay(0.30 + lead)
	for i in values.size():
		var item: Dictionary = values[i]
		var delay := 0.42+i*0.13 + lead
		animation.tween_callback(Effects.reveal.bind(item.column,SETTINGS,line_fade_duration,0.78)).set_delay(delay)
		animation.tween_method(display_count.bind(item.node,item.earned),float(item.initial),float(item.target),float(item.duration)).set_delay(delay)
	if is_instance_valid(bonus_panel):
		animation.tween_callback(Effects.reveal.bind(bonus_panel,SETTINGS,line_fade_duration,0.96)).set_delay(0.95 + lead)
	if is_instance_valid(lines):
		animation.tween_callback(Effects.reveal.bind(lines,SETTINGS,line_fade_duration,0.96)).set_delay(1.05 + lead)
	for node in controls:
		if not node is Button:
			animation.tween_callback(Effects.reveal.bind(node, SETTINGS, line_fade_duration, 0.96)).set_delay(1.05 + lead)
	for button in disabled_states:
		animation.tween_callback(Effects.reveal.bind(button,SETTINGS,line_fade_duration,0.88)).set_delay(1.22 + lead)
	animation.tween_interval(lead + maxf(REVEAL_SECONDS,maxf(title_fade_duration,title_move_duration)))
	animation.chain().tween_callback(finish)
	skip_button.grab_focus()
	if Preferences.skip_cinematics() or Preferences.ui_motion() == 0: skip.call_deferred()

func _build_mothership_frame() -> void:
	mothership_panel = Panel.new()
	mothership_panel.name = "MothershipReceipt"
	mothership_panel.mouse_filter = MOUSE_FILTER_IGNORE
	var frame := Holo.instrument_frame(Color("7fe5e6"), 0.96, 17.0)
	frame.bg_color = Color("0d1e30")
	mothership_panel.add_theme_stylebox_override("panel", frame)
	add_child(mothership_panel)
	command_seal = CommandSeal.new()
	command_seal.name = "CommandSeal"
	mothership_panel.add_child(command_seal)
	ship_name = label(summary.boss_name.to_upper(), 24)
	ship_name.add_theme_color_override("font_color", Holo.DEFAULT.text)
	mothership_panel.add_child(ship_name)
	command_status = label("COMMAND COLLAPSE" if summary.command_collapse else "MOTHERSHIP NEUTRALIZED", 20)
	if summary.system_secured:
		command_status.text += "  ·  SYSTEM SECURED"
	else:
		command_status.text += "  ·  CLEAR REMAINING THREATS"
	command_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	command_status.add_theme_color_override("font_color", Color("7fe5e6"))
	add_child(command_status)


func _build_bonus_receipt() -> void:
	bonus_panel = VBoxContainer.new()
	bonus_panel.name = "NextBattleBonuses"
	bonus_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bonus_panel.add_theme_constant_override("separation", 2)
	add_child(bonus_panel)
	bonus_caption = label("NEXT BATTLE BONUSES", 15)
	bonus_caption.add_theme_color_override("font_color", Holo.DEFAULT.edge)
	bonus_panel.add_child(bonus_caption)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bonus_panel.add_child(row)
	if summary.resource_bonus > 0:
		_bonus_tile(row, "materials", BattleResult.RESOURCE_BONUS_NAME,
			"+%d each · Materials, Energy, Crew" % summary.resource_bonus, Holo.DEFAULT.reward)
	if summary.shield_bonus > 0:
		_bonus_tile(row, "shields", BattleResult.SHIELD_BONUS_NAME,
			"+%d Starting Shields" % summary.shield_bonus, Holo.DEFAULT.friendly)
	animated.append(bonus_panel)


func _bonus_tile(row: HBoxContainer, kind: String, title: String, amount: String, tint: Color) -> void:
	var tile := HBoxContainer.new()
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_theme_constant_override("separation", 6)
	row.add_child(tile)
	var icon := SystemGlyph.new()
	icon.kind = kind
	icon.ink = tint
	icon.custom_minimum_size = Vector2.ONE * 32
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.add_child(icon)
	var text := VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_theme_constant_override("separation", 0)
	tile.add_child(text)
	var title_label := label(title, 17)
	title_label.add_theme_color_override("font_color", tint)
	text.add_child(title_label)
	var amount_label := label(amount, 16)
	text.add_child(amount_label)
	bonus_tiles.append({"tile": tile, "title": title_label, "amount": amount_label, "icon": icon})


# Wrapped labels can report narrow initial minimums until width settles.
func queue_fit() -> void:
	if fit_queued or not is_inside_tree(): return
	fit_queued = true
	fit.call_deferred()

func position_title() -> void:
	if not is_instance_valid(banner): return
	if is_instance_valid(mothership_panel):
		var body := mothership_panel.get_rect()
		banner.position = Vector2(body.position.x + body.size.x * 0.34, body.position.y + body.size.y * lerpf(0.08, 0.045, title_progress))
	else:
		banner.position = Vector2(24,lerpf(size.y*0.29,size.y*0.14,title_progress))

func fit() -> void:
	fit_queued = false
	if not is_instance_valid(banner): return
	var compact := size.y < 530 or size.x < 760
	if is_instance_valid(mothership_panel):
		_fit_mothership(compact)
		_fit_actions()
		return
	var heading_size := clampi(roundi(minf(size.y*0.085,size.x*0.055)),48,68)
	if banner.get_theme_font_size("font_size") != heading_size:
		banner.add_theme_font_size_override("font_size",heading_size)
	banner.size = Vector2(size.x-48,72)
	banner.pivot_offset = banner.size*0.5
	position_title()
	identity_icon.position = Vector2(24,size.y*0.065)
	identity_icon.size = Vector2(size.x-48,36)
	subtitle.position = Vector2(24,size.y*0.28)
	subtitle.size = Vector2(size.x-48,46)
	rewards.columns = values.size() if not summary.victory or size.x >= 620 else 2
	for row in values:
		if row.icon is Label:
			row.icon.add_theme_font_size_override("font_size", 20 if compact else 26)
		else:
			row.icon.custom_minimum_size = Vector2.ONE * (48 if compact else 64)
		row.node.add_theme_font_size_override("font_size", 26 if compact else 34)
		row.caption.add_theme_font_size_override("font_size", 14 if compact else 18)
	rewards.position = Vector2(size.x*0.06,size.y*(0.39 if rewards.columns == values.size() else 0.34))
	rewards.size = Vector2(size.x*0.88,(88 if compact else 110) if rewards.columns == values.size() else 174)
	if not summary.victory:
		# A single centered run statistic, not a row of unrelated rewards.
		var width := minf(340.0, size.x * 0.75)
		rewards.position = Vector2((size.x - width) * 0.5, size.y * 0.40)
		rewards.size = Vector2(width, 96 if compact else 128)
		values[0].node.add_theme_font_size_override("font_size", 40 if compact else 52)
	if is_instance_valid(bonus_panel):
		bonus_caption.add_theme_font_size_override("font_size", 12 if compact else 15)
		for tile in bonus_tiles:
			tile.title.add_theme_font_size_override("font_size", 13 if compact else 17)
			tile.amount.add_theme_font_size_override("font_size", 12 if compact else 16)
			tile.icon.custom_minimum_size = Vector2.ONE * (24 if compact else 32)
		bonus_panel.size = Vector2(size.x * 0.94, 0)
		bonus_panel.position = Vector2(size.x * 0.03, maxf(rewards.position.y + rewards.size.y + 4.0, size.y * 0.60))
	if is_instance_valid(lines):
		lines.position = Vector2(24,size.y*0.63)
		lines.size = Vector2(size.x-48,32)
		details_button.position = Vector2((size.x-160)*0.5 - (86 if summary.can_develop else 0),size.y*0.70)
	_fit_actions()

func _fit_actions() -> void:
	if is_instance_valid(develop_button):
		var primary: Button = $Panel/Continue
		if summary.victory and primary in controls and develop_button.size.x + primary.size.x + 36.0 <= size.x:
			develop_button.position = Vector2((size.x-develop_button.size.x-primary.size.x-12.0)*0.5,size.y*0.82)
		else:
			develop_button.position = Vector2((size.x-develop_button.size.x)*0.5,size.y*0.70)
		develop_button.pivot_offset = develop_button.size * 0.5
	skip_button.position = Vector2(size.x-184,16)
	for node in controls:
		node.position = Vector2((size.x-node.size.x)*0.5,size.y*(0.82 if node is BaseButton else 0.94))
		if summary.victory and node == $Panel/Continue and is_instance_valid(develop_button) and is_equal_approx(develop_button.position.y, node.position.y):
			node.position.x = develop_button.position.x + develop_button.size.x + 12.0
		node.pivot_offset = node.size*0.5


func _fit_mothership(compact: bool) -> void:
	var width := minf(size.x * 0.94, 1440)
	var height := size.y * 0.70
	var body := Rect2((size.x - width) * 0.5, size.y * 0.095, width, height)
	mothership_panel.position = body.position
	mothership_panel.size = body.size
	var left_width := width * 0.32
	var right_x := body.position.x + width * 0.34
	var right_width := width * 0.63
	command_seal.position = Vector2(14, 4)
	command_seal.size = Vector2(left_width - 20, height * 0.72)
	ship_name.size = Vector2(left_width - 20, height * 0.22)
	ship_name.position = Vector2(10, height * 0.72)
	ship_name.add_theme_font_size_override("font_size", 17 if compact else 24)
	ship_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner.add_theme_font_size_override("font_size", clampi(roundi(right_width / 20.0), 22, 46))
	banner.size = Vector2(right_width, height * 0.17)
	banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner.pivot_offset = banner.size * 0.5
	position_title()
	subtitle.add_theme_font_size_override("font_size", 16 if compact else 22)
	subtitle.position = Vector2(right_x, body.position.y + height * 0.23)
	subtitle.size = Vector2(right_width, height * 0.12)
	subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	command_status.position = Vector2(right_x, body.position.y + height * 0.75)
	command_status.size = Vector2(right_width, height * 0.21)
	command_status.add_theme_font_size_override("font_size", 16 if compact else 22)
	for row in values:
		row.icon.custom_minimum_size = Vector2.ONE * (32 if compact else 48)
		row.caption.add_theme_font_size_override("font_size", 13 if compact else 16)
		row.caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.node.add_theme_font_size_override("font_size", 24 if compact else 32)
	rewards.columns = values.size()
	rewards.position = Vector2(right_x, body.position.y + height * 0.40)
	rewards.size = Vector2(right_width, 0)

func display_count(value: float, node: Label, earned: bool) -> void:
	if is_instance_valid(node): node.text = ("%+d" if earned and value > 0 else "%d") % roundi(value)

func finish() -> void:
	if not running: return
	running = false
	$Shade.color.a = 0.9
	for node in animated:
		if is_instance_valid(node): Effects.reset(node)
	for item in values:
		display_count(item.target, item.node, item.earned)
	title_progress = 1.0
	burst.progress = 1.0
	if is_instance_valid(command_seal): command_seal.progress = 1.0
	fit()
	for button in disabled_states:
		if is_instance_valid(button): button.disabled = disabled_states[button]
	# Only hand off focus from Skip. The player may be pressing a battle menu
	# control while the reveal finishes, and taking its focus cancels the click.
	var focused := get_viewport().gui_get_focus_owner()
	skip_button.hide()
	if (focused == null or focused == skip_button) and _can_present() and (not is_instance_valid(details_overlay) or not details_overlay.shade.visible):
		for button in disabled_states:
			if is_instance_valid(button) and not button.disabled:
				button.grab_focus()
				break

func skip() -> void:
	if animation and animation.is_valid(): animation.kill()
	finish()

func _exit_tree() -> void:
	running = false
	if animation and animation.is_valid(): animation.kill()
	for node in animated:
		if is_instance_valid(node): Effects.reset(node)
