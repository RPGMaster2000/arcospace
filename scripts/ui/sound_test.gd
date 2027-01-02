extends Control
## Developer-only listening desk. One isolated voice; never calls gameplay audio routing.
signal closed
const Catalog = preload("res://scripts/audio/sound_test_catalog.gd")
const Build = preload("res://scripts/build_profile.gd")
const Sound = preload("res://scripts/audio/sfx.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Layout = preload("res://scripts/ui/battle_layout.gd")
const Metrics = preload("res://scripts/ui/responsive_metrics.gd")
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
const MusicBank = preload("res://scripts/audio/music_preview.gd")
var panel: PanelContainer
var groups: OptionButton
var cues: ItemList
var takes: ItemList
var explanation: Label
var bank_status: Label
var status: Label
var play_button: Button
var stop_button: Button
var back_button: Button
var voice: AudioStreamPlayer
var group := -1
var cue_id := ""
var selected := -1
var private_bank: RefCounted
var stock_catalog: Resource
var variants: Array[Dictionary] = []
var music_roots: Array = MusicBank.ROOTS.duplicate()
var _touch := -1
var _origin := Vector2.ZERO
var _scroll: ScrollBar
var _scroll_start := 0.0
var _dragged := false
var _closing := false

func _ready() -> void:
	if not Build.developer_tools():
		queue_free()
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	voice = AudioStreamPlayer.new()
	voice.bus = &"SFX"
	add_child(voice)
	voice.finished.connect(_finished)
	get_node("/root/Music").begin_sound_test(self)
	panel = PanelContainer.new()
	var frame := Holo.frame("dialog")
	frame.frame_texture = null
	frame.background_texture = null
	frame.ornament = null
	frame.bg_color = Color(0.055, 0.105, 0.16, 0.98)
	panel.add_theme_stylebox_override("panel", frame)
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var heading := _label("Sound Test", 28)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	back_button = _button("Back to Settings", close)
	header.add_child(back_button)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	column.add_child(body)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.0
	body.add_child(left)
	groups = OptionButton.new()
	groups.accessibility_name = "Sound bank"
	for name_text in Catalog.GROUPS: groups.add_item(name_text)
	Holo.action(groups, Color.TRANSPARENT, false)
	left.add_child(groups)
	groups.item_selected.connect(select_group)
	bank_status = _label("", 17)
	bank_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(bank_status)
	cues = ItemList.new()
	cues.accessibility_name = "Mapped sound cues"
	cues.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(cues)
	cues.item_selected.connect(select_cue)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.05
	body.add_child(right)
	explanation = _label("", 21)
	explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(explanation)
	takes = ItemList.new()
	takes.accessibility_name = "Installed sound variants"
	takes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(takes)
	takes.item_selected.connect(_select_variant)
	var buttons := HBoxContainer.new()
	right.add_child(buttons)
	play_button = _button("Play selected", play_selected)
	play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(play_button)
	stop_button = _button("Stop", _stop_pressed)
	stop_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(stop_button)
	status = _label("", 17)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status)
	resized.connect(_fit)
	get_viewport().size_changed.connect(_fit)
	select_group(0)
	_fit.call_deferred()
	groups.grab_focus()

func _label(text: String, preferred: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", Presentation.UI_FONT)
	label.add_theme_color_override("font_color", Holo.DEFAULT.text)
	label.set_meta("sound_font", preferred)
	return label

func _button(text: String, activate: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.set_meta("sound_font", 20)
	# No normal UI click/confirm SFX over the audition itself.
	Holo.action(button, Color.TRANSPARENT, false)
	button.pressed.connect(activate)
	return button

func _fit() -> void:
	if not is_instance_valid(panel) or not is_inside_tree(): return
	var safe: Rect2 = Layout.safe_bounds(size, Layout.safe_insets(self)).grow(-18)
	var metrics = Metrics.from_control(self)
	for child in panel.find_children("*", "Control", true, false):
		if child is Label or child is BaseButton or child is ItemList:
			child.add_theme_font_override("font", Presentation.UI_FONT)
			child.add_theme_font_size_override("font_size", metrics.font_pixels(int(child.get_meta("sound_font", 19))))
		if child is BaseButton:
			child.custom_minimum_size.y = metrics.action_height(44.0)
		if child is ItemList:
			var text_height: float = child.get_theme_font("font").get_height(child.get_theme_font_size("font_size"))
			child.add_theme_constant_override("v_separation", maxi(6, ceili(metrics.action_height(44.0) - text_height)))
	panel.size = safe.size.min(Vector2(1180, 680))
	panel.position = safe.get_center() - panel.size * 0.5

func select_group(index: int) -> void:
	if not Build.developer_tools() or index < 0 or index >= Catalog.GROUPS.size(): return
	stop()
	group = index
	groups.select(index)
	private_bank = Catalog.bank(index)
	stock_catalog = null
	cues.clear()
	var ids: Array = []
	if index < 4:
		ids = Catalog.definitions(index).keys()
	elif index == 4:
		ids = MusicBank.POOLS.keys()
	elif index == 5:
		stock_catalog = get_node("/root/Sfx").catalog
	else:
		stock_catalog = load(Catalog.QVANTOR)
	if stock_catalog != null:
		for event in stock_catalog.events:
			if event != null: ids.append(str(event.event_id))
	if index <= 4:
		var roots: Array = music_roots if index == 4 else private_bank.roots
		var presence := Catalog.presence(index, roots)
		bank_status.text = "Bank not installed (0/%d files)" % presence.y if presence.x == 0 else "%d/%d files present · validate selected takes" % [presence.x, presence.y]
	else:
		bank_status.text = "%d mapped fallback cues" % ids.size()
	for key in ids:
		var text := str(key).replace("_", " ").capitalize()
		if index == 4: text = Catalog.MUSIC_CONTEXT.get(key, text)
		cues.add_item(text)
		cues.set_item_metadata(cues.item_count - 1, str(key))
	if not ids.is_empty():
		cues.select(0)
		select_cue(0)
	else:
		cue_id = ""
		variants.clear()
		takes.clear()
		explanation.text = "No mapped cues."
		_update_play_state()

func select_cue(index: int) -> void:
	if not Build.developer_tools() or index < 0 or index >= cues.item_count: return
	stop()
	cues.select(index)
	cue_id = str(cues.get_item_metadata(index))
	variants.clear()
	takes.clear()
	selected = -1
	explanation.text = Catalog.context(group, cue_id)
	if group < 4:
		var spec: Array = Catalog.definitions(group)[cue_id]
		var gain_db := float(spec[1])
		if group == 1 and cue_id == "victory":
			gain_db += linear_to_db(Catalog.Ground.outcome_gain("VICTORY"))
			explanation.text += " Includes the quieter liberation victory presentation gain."
		if group == 3 and cue_id == "liberation_reward":
			gain_db += linear_to_db(Catalog.Starfront.liberation_reward_gain())
			explanation.text += " Includes the quiet receipt presentation gain."
		if group == 3 and cue_id == "optical_transfer":
			gain_db += linear_to_db(Catalog.Starfront.optical_transfer_gain())
			explanation.text += " Includes restrained iris presentation gain."
		for id in str(spec[0]).split(" "):
			var stream: AudioStream = private_bank._take(id)
			_append_take(id, stream, gain_db, float(spec[2]))
		if spec.size() > 6:
			explanation.text += " Runtime also layers " + str(spec[6]).replace("_", " ") + ". Audition that cue separately."
	elif group == 4:
		for id in MusicBank.POOLS[cue_id]:
			var present := false
			for directory in music_roots:
				if FileAccess.file_exists(str(directory) + id + ".ogg"): present = true
			# Validate selected music lazily at Play; never hold whole tracks in the list.
			_append_take(id, null, get_node("/root/Music").BASE_VOLUME_DB, 1.0, present)
	else:
		var event: Resource = stock_catalog.find_event(StringName(cue_id)) if stock_catalog != null else null
		if event != null:
			for i in event.streams.size():
				_append_take("Variant %d" % (i + 1), event.streams[i] if event.enabled else null, event.volume_db, event.pitch_scale)
	for i in variants.size():
		if variants[i].present:
			takes.select(i)
			selected = i
			break
	_update_play_state()
	var count := variants.filter(func(item): return item.present).size()
	status.text = "%d/%d takes available · Authored gain and pitch; no random offsets or added layers." % [count, variants.size()]
	if count == 0: status.text = "No installed recording for this cue. Runtime may use stock fallback."

func _append_take(id: String, stream: AudioStream, gain: float, pitch: float, file_present := false) -> void:
	var present := stream != null or file_present
	variants.append({"id": id, "stream": stream, "gain": gain, "pitch": pitch, "present": present})
	var shown := Catalog.music_title(id) if group == 4 else id
	var label := shown + ("  ·  %.1f dB / %.2fx" % [gain, pitch] if present else "  ·  missing / unavailable")
	takes.add_item(label)
	takes.set_item_tooltip(takes.item_count - 1, "%s · ID: %s · %.1f dB · %.2fx" % [shown, id, gain, pitch])
	takes.set_item_disabled(takes.item_count - 1, not present)

func _select_variant(index: int) -> void:
	stop()
	selected = index if index >= 0 and index < variants.size() and variants[index].present else -1
	_update_play_state()

func _update_play_state() -> void:
	play_button.disabled = selected < 0 or selected >= variants.size() or not variants[selected].present
	stop_button.disabled = not voice.playing

func play_selected() -> void:
	if not Build.developer_tools() or selected < 0 or selected >= variants.size(): return
	stop()
	var item := variants[selected]
	if not item.present: return
	var music = get_node("/root/Music")
	var sfx = get_node("/root/Sfx")
	if (group == 4 and (not music.enabled or music.volume <= 0.0)) or (group != 4 and sfx.volume <= 0.0):
		status.text = "Muted in Settings. Restore the relevant audio volume to listen."
		return
	var stream: AudioStream = Catalog.music_take(cue_id, item.id, music_roots) if group == 4 else item.stream
	if stream == null:
		status.text = "Recording missing or invalid; no substitute played."
		return
	voice.bus = &"Music" if group == 4 else &"SFX"
	voice.stream = Sound.one_shot(stream)
	voice.volume_db = item.gain
	voice.pitch_scale = item.pitch
	voice.play()
	stop_button.disabled = false
	var shown: String = "%s (%s)" % [Catalog.music_title(item.id), item.id] if group == 4 else item.id
	status.text = "Playing %s · %.1f dB · %.2fx · one take only." % [shown, item.gain, item.pitch]

func stop() -> void:
	if is_instance_valid(voice):
		voice.stop()
		voice.stream = null
	if is_instance_valid(stop_button): stop_button.disabled = true

func _stop_pressed() -> void:
	stop()
	status.text = "Stopped. Select any take to compare."

func _finished() -> void:
	stop()
	status.text = "Finished. Select any take to compare."

func _process(_delta: float) -> void:
	if not Build.developer_tools():
		close()
		return
	if voice.playing:
		var music = get_node("/root/Music")
		var sfx = get_node("/root/Sfx")
		if (voice.bus == &"Music" and (not music.enabled or music.volume <= 0.0)) or (voice.bus == &"SFX" and sfx.volume <= 0.0):
			stop()
			status.text = "Muted in Settings."

func close() -> void:
	if _closing: return
	_closing = true
	stop()
	var music = get_node_or_null("/root/Music")
	if music != null: music.end_sound_test(get_instance_id())
	hide()
	closed.emit()
	queue_free()

func _exit_tree() -> void:
	var music = get_node_or_null("/root/Music")
	if music != null: music.end_sound_test(get_instance_id())

func _input(event: InputEvent) -> void:
	if _closing or not is_visible_in_tree() or groups.get_popup().visible: return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
		return
	# The Settings screen normally delays touch clicks until release. Do the
	# same here and route a vertical list drag to scrolling, never playback.
	if event is InputEventMouseButton or event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		if event.pressed and _touch < 0:
			_touch = event.index
			_origin = event.position
			_dragged = false
			_scroll = null
			for list in [cues, takes]:
				if list.get_global_rect().has_point(_origin):
					_scroll = list.get_v_scroll_bar()
					_scroll_start = _scroll.value
			get_viewport().set_input_as_handled()
		elif not event.pressed and event.index == _touch:
			_touch = -1
			get_viewport().set_input_as_handled()
			if not event.canceled and not _dragged and event.position.distance_to(_origin) < 10.0:
				_tap.call_deferred(event.position)
	elif event is InputEventScreenDrag and event.index == _touch:
		var delta: Vector2 = event.position - _origin
		if delta.length() >= 10.0: _dragged = true
		if _dragged and is_instance_valid(_scroll): _scroll.value = _scroll_start - delta.y
		get_viewport().set_input_as_handled()

func _tap(at: Vector2) -> void:
	if _closing or not is_visible_in_tree(): return
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		get_viewport().push_input(event, true)
