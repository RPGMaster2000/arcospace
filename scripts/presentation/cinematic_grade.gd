extends Node
## Opt-in 3D grading for every environment, including independent PoI viewports.
## Never grades Canvas/UI layers or changes simulation or scene lighting.
signal changed(sky: Vector4)

const GradeCurve = preload("res://scripts/presentation/cinematic_grade_curve.gd")
const Build = preload("res://scripts/build_profile.gd")
const CONFIG := "user://cinematic_grade.cfg"
const SLOT_NAMES := ["Reference", "Space", "Battle", "Interiors"]
const NEUTRAL_SKY := Vector4(0.0, 0.0, 1.0, 1.0)

var grade := GradeCurve.sanitized()
var enabled := false
var shortcut_enabled := false
var slot := 0
var _config := ConfigFile.new()
var _config_path := CONFIG
var _bypass := false
var _known := {} # Instance id -> WeakRef for environment-bearing nodes.
var _original := {} # Resource -> pre-grade adjustment settings.
var _lut: ImageTexture
var _pending := false
var _dirty := true
var _interval := 0.0
var _last_access := false
var _panel: CanvasLayer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_config.load(_config_path)
	slot = clampi(int(_config.get_value("active", "slot", 0)), 0, SLOT_NAMES.size() - 1)
	shortcut_enabled = _config.get_value("active", "shortcut", false) == true
	enabled = _config.get_value("active", "enabled", false) == true
	load_slot(slot)
	get_tree().node_added.connect(_track)
	for child in get_tree().root.get_children(): _track_tree(child)

func _track_tree(node: Node) -> void:
	_track(node)
	for child in node.get_children(): _track_tree(child)

func _track(node: Node) -> void:
	if not node is WorldEnvironment and not node is Camera3D: return
	_known[node.get_instance_id()] = weakref(node)
	_queue_refresh()

func _process(delta: float) -> void:
	var access := Build.developer_tools()
	if _last_access != access:
		_last_access = access
		_queue_refresh()
		if not access and is_instance_valid(_panel): _panel.close()
	_update_shortcut()
	if not active(): return
	_interval += delta
	if _interval >= 0.24:
		_interval = 0.0
		# Some scene light rigs replace the resource after entering the tree.
		_refresh()

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.keycode != KEY_F8:
		return
	if is_instance_valid(_panel) and _panel.opened:
		_panel.close()
	elif Build.developer_tools() and not get_tree().paused:
		open_panel()
	else:
		return
	get_viewport().set_input_as_handled()

func active() -> bool:
	return enabled and not _bypass and Build.developer_tools()

func sky_parameters() -> Vector4:
	if not active(): return NEUTRAL_SKY
	return Vector4(grade.sky_exposure, grade.sky_black, grade.sky_peak, grade.sky_stars)

func atmosphere_parameters() -> Vector4:
	if not active(): return Vector4.ONE
	return Vector4(grade.sky_glow, grade.sky_structure, grade.sky_distance, grade.sky_grain)

func set_grade(values: Dictionary) -> void:
	grade = GradeCurve.sanitized(values)
	_dirty = true
	_queue_refresh()

func set_enabled(value: bool) -> void:
	enabled = value
	_queue_refresh()

func compare_original(value: bool) -> void:
	_bypass = value
	_refresh()
	changed.emit(sky_parameters())

func load_slot(index: int) -> void:
	slot = clampi(index, 0, SLOT_NAMES.size() - 1)
	set_grade(GradeCurve.sanitized(_config.get_value("presets", str(slot), {})))

func save_slot() -> Error:
	_config.set_value("presets", str(slot), grade.duplicate())
	_config.set_value("active", "slot", slot)
	_config.set_value("active", "enabled", enabled)
	_config.set_value("active", "shortcut", shortcut_enabled)
	return _config.save(_config_path)

func settings_access_changed() -> void:
	_queue_refresh()

func _queue_refresh() -> void:
	if _pending: return
	_pending = true
	_commit.call_deferred()

func _commit() -> void:
	_pending = false
	if not is_inside_tree(): return
	_refresh()
	changed.emit(sky_parameters())

func _refresh() -> void:
	var targets := {}
	if active() and GradeCurve.has_color_grade(grade):
		for id in _known.keys():
			var node: Node = _known[id].get_ref()
			if not is_instance_valid(node) or not node.is_inside_tree():
				_known.erase(id)
				continue
			var env: Environment = node.environment
			if env != null: targets[env] = true
	else:
		for id in _known.keys():
			var node: Node = _known[id].get_ref()
			if not is_instance_valid(node) or not node.is_inside_tree(): _known.erase(id)
	for env: Environment in _original.keys():
		if targets.has(env): continue
		var saved: Array = _original[env]
		env.adjustment_enabled = saved[0]
		env.adjustment_color_correction = saved[1]
		env.adjustment_saturation = saved[2]
		_original.erase(env)
	if targets.is_empty(): return
	if _dirty or _lut == null:
		_lut = GradeCurve.lut(grade)
		_dirty = false
	var saturation := lerpf(1.0, grade.saturation, grade.mix)
	for env: Environment in targets:
		if not _original.has(env):
			_original[env] = [env.adjustment_enabled, env.adjustment_color_correction, env.adjustment_saturation]
		if env.adjustment_color_correction != _lut: env.adjustment_color_correction = _lut
		if not is_equal_approx(env.adjustment_saturation, saturation): env.adjustment_saturation = saturation
		env.adjustment_enabled = true

func open_panel() -> void:
	if not Build.developer_tools(): return
	_ensure_panel()
	_panel.present(self)

func _ensure_panel() -> void:
	if is_instance_valid(_panel): return
	# Load the optional developer UI after startup; on a fresh checkout the
	# autoload can initialize before the editor has indexed UI classes.
	_panel = load("res://scripts/ui/cinematic_grade_panel.gd").new()
	add_child(_panel)

func _update_shortcut() -> void:
	if shortcut_enabled and Build.developer_tools():
		_ensure_panel()
	if is_instance_valid(_panel):
		_panel.set_shortcut_visible(shortcut_enabled and Build.developer_tools())
