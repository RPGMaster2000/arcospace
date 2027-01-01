extends Node
# RESPONSIBILITY: Play catalog events with bounded voices, isolated RNG and scene ownership.
# DOES NOT: Resolve gameplay, select music or synthesize audio at runtime.
@export var catalog: Resource
const POOL_SIZE: int = 12
const SpaceBank = preload("res://scripts/audio/space_bank.gd")
const GroundBank = preload("res://scripts/audio/ground_bank.gd")
const InterfaceBank = preload("res://scripts/audio/interface_bank.gd")
const StarfrontBank = preload("res://scripts/audio/starfront_bank.gd")
var _interface_requested := true
var _starfront_requested := true
var _interface_bank: RefCounted
var _starfront_bank: RefCounted
var _ground_requested := true
var _ground_bank: RefCounted
var _space_requested := true
var _space_bank: RefCounted
var _last_take := {}
const SETTINGS_PATH = preload("res://scripts/ui/menu_preferences.gd").PATH
const BuildProfile = preload("res://scripts/build_profile.gd")
const QVANTOR_CATALOG = "res://resources/audio/sound_catalog_qvantor.tres"
var volume: float = 1.0
var players: Array[AudioStreamPlayer] = []
var _rng := RandomNumberGenerator.new()
var _last_played: Dictionary = {}
var _ui_confirm_frame: int = -10
var _qvantor_requested: bool = false
var _qvantor_active: bool = false
var _qvantor_catalog: Resource
var _loop_voices: Dictionary = {}


func _ready() -> void:
	# Load after import; @tool card scripts can parse this singleton on a clean editor scan.
	if catalog == null:
		catalog = load("res://resources/audio/sound_catalog.tres")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize() # Independent generator; never call global rand* functions here.
	for index in range(POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.bus = &"SFX"
		add_child(player)
		players.append(player)
		player.finished.connect(_release.bind(player))
	var settings := ConfigFile.new()
	settings.load(SETTINGS_PATH)
	set_volume(float(settings.get_value("sfx", "volume", 1.0)), false)
	# Retire old opt-in flags; new developer-only A/B settings default to the standard GDC mix.
	_space_requested = bool(settings.get_value("sfx", "gdc_space_enabled", true))
	_ground_requested = bool(settings.get_value("sfx", "gdc_ground_enabled", true))
	_interface_requested = bool(settings.get_value("sfx", "gdc_interface_enabled", true))
	_starfront_requested = bool(settings.get_value("sfx", "gdc_starfront_enabled", true))
	_qvantor_requested = bool(settings.get_value("sfx", "qvantor_preview", false))
	refresh_qvantor_access()


func set_volume(value: float, persist: bool = true) -> void:
	volume = clampf(value, 0.0, 1.0)
	var bus: int = AudioServer.get_bus_index(&"SFX")
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.0001)) - 8.0)
		AudioServer.set_bus_mute(bus, volume <= 0.0)
	if volume <= 0.0:
		stop_all() # Unmuting must not resume old impacts.
	if persist:
		var settings := ConfigFile.new()
		settings.load(SETTINGS_PATH)
		settings.set_value("sfx", "volume", volume)
		if settings.save(SETTINGS_PATH) != OK:
			push_warning("Could not save Sound Effects Volume")



# Developer-only A/B switch. Persist the requested presentation preference, but
# never play the new bank on a locked or ordinary playtest session.
func qvantor_preview_requested() -> bool:
	return _qvantor_requested


func qvantor_preview_active() -> bool:
	return _qvantor_requested and BuildProfile.developer_tools()


func set_qvantor_preview(enabled: bool, persist: bool = true) -> Error:
	if enabled and not BuildProfile.developer_tools():
		return ERR_UNAUTHORIZED
	if persist:
		var settings := ConfigFile.new()
		settings.load(SETTINGS_PATH)
		settings.set_value("sfx", "qvantor_preview", enabled)
		var error := settings.save(SETTINGS_PATH)
		if error != OK:
			return error
	_qvantor_requested = enabled
	refresh_qvantor_access()
	return OK


func space_requested() -> bool:
	return _space_requested

func space_preview_active() -> bool:
	return _space_requested or not BuildProfile.developer_tools()


func set_space_preview(enabled: bool, persist := true) -> Error:
	if not BuildProfile.developer_tools(): return ERR_UNAUTHORIZED
	if persist:
		var settings := ConfigFile.new()
		settings.load(SETTINGS_PATH)
		settings.set_value("sfx", "gdc_space_enabled", enabled)
		var error := settings.save(SETTINGS_PATH)
		if error != OK: return error
	_space_requested = enabled
	_refresh_space()
	return OK

func _refresh_space() -> void:
	var active := space_preview_active()
	if active == (_space_bank != null): return
	# Only the battle subtree changes banks. Leave UI, music and map loops alone.
	for voice in players:
		if voice.get_meta(&"space_board", 0) != 0: _release(voice)
	_space_bank = SpaceBank.new() if active else null
	_last_take.clear()
	for key in _last_played.keys():
		if str(key).begins_with("space_"): _last_played.erase(key)

func stop_space(board: Node) -> void:
	for voice in players:
		if voice.get_meta(&"space_board", 0) == board.get_instance_id() and voice.get_meta(&"private_take", false):
			_release(voice)

static func space_board(scope: Node) -> Node:
	while is_instance_valid(scope):
		if scope.has_meta(&"space_audio_board"): return scope
		scope = scope.get_parent()
	return null

# A supplemental cue has no fallback. A substitution always names its stock event.
static func space(cue: StringName, scope: Node, fallback := &"", gain := 1.0) -> bool:
	if not is_instance_valid(scope) or not scope.is_inside_tree(): return false
	var service := scope.get_node_or_null("/root/Sfx")
	return service.play_event(fallback, scope, gain, cue) if service != null else false

func ground_requested() -> bool:
	return _ground_requested

func ground_preview_active() -> bool:
	return _ground_requested or not BuildProfile.developer_tools()

func set_ground_preview(enabled: bool, persist := true) -> Error:
	if not BuildProfile.developer_tools(): return ERR_UNAUTHORIZED
	if persist:
		var settings := ConfigFile.new()
		settings.load(SETTINGS_PATH)
		settings.set_value("sfx", "gdc_ground_enabled", enabled)
		var error := settings.save(SETTINGS_PATH)
		if error != OK: return error
	_ground_requested = enabled
	_refresh_ground()
	return OK

func _refresh_ground() -> void:
	var active := ground_preview_active()
	if active == (_ground_bank != null): return
	for voice in players:
		if voice.get_meta(&"ground_board", 0) != 0: _release(voice)
	_ground_bank = GroundBank.new() if active else null
	for key in _last_take.keys():
		if str(key).begins_with("ground_"): _last_take.erase(key)
	for key in _last_played.keys():
		if str(key).begins_with("ground_"): _last_played.erase(key)

func stop_ground(board: Node) -> void:
	for voice in players:
		if voice.get_meta(&"ground_board", 0) == board.get_instance_id() and voice.get_meta(&"private_take", false):
			_release(voice)

static func ground_board(scope: Node) -> Node:
	while is_instance_valid(scope):
		if scope.has_meta(&"ground_audio_board"): return scope
		scope = scope.get_parent()
	return null

static func ground(cue: StringName, scope: Node, fallback := &"", gain := 1.0) -> bool:
	if not is_instance_valid(scope) or not scope.is_inside_tree(): return false
	var service := scope.get_node_or_null("/root/Sfx")
	return service.play_event(fallback, scope, gain, cue) if service != null else false

func interface_requested() -> bool:
	return _interface_requested

func starfront_requested() -> bool:
	return _starfront_requested

func interface_preview_active() -> bool:
	return _interface_requested or not BuildProfile.developer_tools()

func starfront_preview_active() -> bool:
	return _starfront_requested or not BuildProfile.developer_tools()

func set_interface_preview(enabled: bool, persist := true) -> Error:
	var error := _save_presentation_preview("gdc_interface_enabled", enabled, persist)
	if error != OK: return error
	_interface_requested = enabled
	_refresh_interaction_previews()
	return OK

func set_starfront_preview(enabled: bool, persist := true) -> Error:
	var error := _save_presentation_preview("gdc_starfront_enabled", enabled, persist)
	if error != OK: return error
	_starfront_requested = enabled
	_refresh_interaction_previews()
	return OK

func _save_presentation_preview(key: String, enabled: bool, persist: bool) -> Error:
	if not BuildProfile.developer_tools(): return ERR_UNAUTHORIZED
	if not persist: return OK
	var settings := ConfigFile.new()
	settings.load(SETTINGS_PATH)
	settings.set_value("sfx", key, enabled)
	return settings.save(SETTINGS_PATH)

func _clear_preview_prefix(prefix: String) -> void:
	for voice in players:
		if voice.get_meta(&"private_take", false) and str(voice.get_meta(&"event", "")).begins_with(prefix):
			_release(voice)
	for key in _last_take.keys():
		if str(key).begins_with(prefix): _last_take.erase(key)
	for key in _last_played.keys():
		if str(key).begins_with(prefix): _last_played.erase(key)

func _refresh_interaction_previews() -> void:
	var ui_active := interface_preview_active()
	if ui_active != (_interface_bank != null):
		_clear_preview_prefix("ui_preview_")
		_interface_bank = InterfaceBank.new() if ui_active else null
	var chart_active := starfront_preview_active()
	if chart_active != (_starfront_bank != null):
		_clear_preview_prefix("starfront_preview_")
		_starfront_bank = StarfrontBank.new() if chart_active else null

# Explicit Starfront calls are made only after the actual chart event/commit.
# A generic UI fallback may still use the independently enabled UI bank.
func play_starfront(cue: StringName, scope: Node, fallback := &"", gain := 1.0) -> bool:
	if volume <= 0.0 or gain <= 0.0 or not is_instance_valid(scope) or not scope.is_inside_tree(): return false
	if starfront_preview_active():
		refresh_qvantor_access()
		if _starfront_bank != null:
			var event: Resource = _starfront_bank.resolve(cue)
			if event != null: return _voice(event, scope, gain, null, true)
	return play_event(fallback, scope, gain) if fallback != &"" else false

static func starfront(cue: StringName, scope: Node, fallback := &"", gain := 1.0) -> bool:
	if not is_instance_valid(scope) or not scope.is_inside_tree(): return false
	var service := scope.get_node_or_null("/root/Sfx")
	return service.play_starfront(cue, scope, fallback, gain) if service != null else false

static func interface_cue(cue: StringName, scope: Node, fallback := &"", gain := 1.0) -> bool:
	if not is_instance_valid(scope) or not scope.is_inside_tree(): return false
	var service := scope.get_node_or_null("/root/Sfx")
	return service.play_event(fallback, scope, gain, cue) if service != null else false

func refresh_qvantor_access() -> void:
	_refresh_space()
	_refresh_ground()
	_refresh_interaction_previews()
	var active := qvantor_preview_active()
	if active and _qvantor_catalog == null:
		_qvantor_catalog = load(QVANTOR_CATALOG)
	if active == _qvantor_active:
		return
	_qvantor_active = active
	stop_all()
	_last_played.clear()
	# The map engine is outside the impact voice pool. Swap its stream in place
	# while retaining ownership, fade volume, paused and playing state.
	for key in _loop_voices.keys():
		var entry: Dictionary = _loop_voices[key]
		var player := entry.player.get_ref() as AudioStreamPlayer
		var scope := entry.scope.get_ref() as Node
		if not is_instance_valid(player) or not is_instance_valid(scope) or not scope.is_inside_tree():
			_loop_voices.erase(key)
			continue
		var event := _event_for(entry.event)
		if event == null or not event.enabled or event.streams.is_empty() or event.streams[0] == null:
			player.stop()
			player.stream = null
			continue
		var playing := player.playing
		var paused := player.stream_paused
		player.stop()
		_apply_loop(player, event)
		if playing:
			player.play()
			player.stream_paused = paused


func _event_for(event_id: StringName) -> Resource:
	if _qvantor_active and _qvantor_catalog != null:
		var alternate: Resource = _qvantor_catalog.find_event(event_id)
		if alternate != null:
			return alternate
	return catalog.find_event(event_id) if catalog != null else null


func event_for(event_id: StringName) -> Resource:
	# Other developer entry points may change the build gate without using Settings.
	refresh_qvantor_access()
	return _event_for(event_id)


# Scope is the existing presentation node. Its exit stops all its voices immediately.
# Missing events, empty variant lists and null streams fail silently without gameplay effects.
func play_event(event_id: StringName, scope: Node, gain := 1.0, cue := &"") -> bool:
	if volume <= 0.0 or gain <= 0.0 or not is_instance_valid(scope) or not scope.is_inside_tree():
		return false
	if cue == &"": cue = event_id
	var ground_owner := ground_board(scope) if GroundBank.GROUND_CUES.has(cue) else null
	if ground_owner != null and ground_preview_active():
		refresh_qvantor_access()
		if _ground_bank != null:
			var ground_event: Resource = _ground_bank.resolve(cue)
			if ground_event != null:
				return _voice(ground_event, scope, gain, ground_owner, true)
	var board := space_board(scope) if SpaceBank.CUES.has(cue) else null
	if board != null and space_preview_active():
		refresh_qvantor_access()
		if _space_bank != null:
			var private_event: Resource = _space_bank.resolve(cue)
			if private_event != null:
				if board.get_meta(&"space_audio_skip", false): return false
				var sounded := _voice(private_event, scope, gain, board, true)
				var spec: Array = SpaceBank.CUES[cue]
				if sounded and spec.size() > 6:
					var layer: Resource = _space_bank.resolve(spec[6])
					if layer != null: _voice(layer, scope, gain, board, true)
				# Throttle or voice exhaustion must never retrigger the stock sound.
				return sounded
	if interface_preview_active() and InterfaceBank.UI_CUES.has(cue):
		refresh_qvantor_access()
		if _interface_bank != null:
			var ui_event: Resource = _interface_bank.resolve(cue)
			if ui_event != null: return _voice(ui_event, scope, gain, null, true)
	if event_id == &"": return false
	return _voice(event_for(event_id), scope, gain, board, false)

func _voice(event: Resource, scope: Node, gain: float, board: Node, private_take: bool) -> bool:
	if event == null or not event.enabled: return false
	var event_id: StringName = event.event_id
	var streams: Array[AudioStream] = []
	for stream in event.streams:
		if stream != null:
			streams.append(stream)
	if streams.is_empty():
		return false
	var now: float = Time.get_ticks_msec() / 1000.0
	var key: StringName = event.replay_group if event.replay_group != &"" else event_id
	if now - float(_last_played.get(key, -10000.0)) < event.replay_interval:
		return false
	var count: int = 0
	var free_voice: AudioStreamPlayer
	var victim: AudioStreamPlayer
	for player in players:
		if not player.playing:
			free_voice = player
			continue
		if player.get_meta(&"event", &"") == event_id:
			count += 1
		if int(player.get_meta(&"priority", 0)) < event.priority:
			if (
				victim == null
				or int(player.get_meta(&"priority")) < int(victim.get_meta(&"priority"))
				or (
					int(player.get_meta(&"priority")) == int(victim.get_meta(&"priority"))
					and float(player.get_meta(&"started")) < float(victim.get_meta(&"started"))
				)
			):
				victim = player
	if count >= event.concurrency_limit:
		return false
	var voice: AudioStreamPlayer = free_voice if free_voice != null else victim
	if voice == null:
		return false
	voice.stop()
	# A lightweight stream duplicate shares PCM data until modified. Force imported
	# WAV/OGG/MP3 replacements to one-shot without mutating the catalog resource.
	var index := _rng.randi_range(0, streams.size() - 1)
	if private_take:
		if streams.size() > 1 and index == _last_take.get(event_id, -1):
			index = (index + _rng.randi_range(1, streams.size() - 1)) % streams.size()
		_last_take[event_id] = index
		gain *= _rng.randf_range(0.91, 1.0)
	voice.set_meta(&"private_take", private_take)
	voice.set_meta(&"space_board", board.get_instance_id() if board != null and not board.has_meta(&"ground_audio_board") else 0)
	voice.set_meta(&"ground_board", board.get_instance_id() if board != null and board.has_meta(&"ground_audio_board") else 0)
	var stream := one_shot(streams[index])
	voice.stream = stream
	voice.volume_db = event.volume_db + linear_to_db(clampf(gain, 0.0001, 1.0))
	voice.pitch_scale = event.pitch_scale * (1.0 + _rng.randf_range(-event.pitch_variation, event.pitch_variation))
	voice.set_meta(&"event", event_id)
	voice.set_meta(&"priority", event.priority)
	voice.set_meta(&"started", now)
	voice.set_meta(&"frame", Engine.get_process_frames())
	voice.set_meta(&"scope", scope.get_instance_id())
	var on_exit: Callable = stop_scope.bind(scope.get_instance_id())
	if not scope.tree_exiting.is_connected(on_exit):
		scope.tree_exiting.connect(on_exit, CONNECT_ONE_SHOT)
	_last_played[key] = now
	voice.play()
	return true


static func one_shot(source: AudioStream) -> AudioStream:
	if source == null: return null
	var stream := source.duplicate() as AudioStream
	if stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	elif stream is AudioStreamOggVorbis or stream is AudioStreamMP3:
		stream.loop = false
	return stream


func _release(player: AudioStreamPlayer) -> void:
	player.stop()
	player.stream = null
	player.set_meta(&"event", &"")
	player.set_meta(&"space_board", 0)
	player.set_meta(&"ground_board", 0)
	player.set_meta(&"private_take", false)


func stop_scope(scope_id: int) -> void:
	for player in players:
		if int(player.get_meta(&"scope", 0)) == scope_id:
			_release(player)


func stop_all() -> void:
	for player in players:
		_release(player)


# Opt-in binding at shared UI factories; no tree-wide scanning or generic event bus.
func bind_button(button: BaseButton, confirmation := true) -> void:
	button.set_meta(&"sfx_confirmation", confirmation)
	if button.has_meta(&"sfx_bound"):
		return
	button.set_meta(&"sfx_bound", true)
	# Hover is silent. Defer keyboard/controller focus until the pointer press and
	# its confirmation have been handled, so clicking cannot also sound navigation.
	button.focus_entered.connect(func(): _focus_ui.call_deferred(weakref(button)))
	# pressed already passed the input/disabled guard; an action may disable its button.
	button.pressed.connect(func(): _queue_confirm(button))


func _queue_confirm(button: BaseButton) -> void:
	if not is_instance_valid(button) or not button.is_inside_tree():
		return
	_ui_confirm_frame = Engine.get_process_frames()
	var screen: Node = button.get_tree().current_scene
	var scope: Node = screen if is_instance_valid(screen) else button
	# Wait until every pressed callback has supplied its more specific action cue.
	_confirm_ui.call_deferred(weakref(scope), _ui_confirm_frame, bool(button.get_meta(&"sfx_confirmation", true)))


func _confirm_ui(scope_ref: WeakRef, input_frame: int, confirmation := true) -> void:
	var scope: Node = scope_ref.get_ref() as Node
	if not is_instance_valid(scope): return
	for player in players:
		if (
			player.playing
			and int(player.get_meta(&"frame", -1)) == input_frame
			and int(player.get_meta(&"priority", 0)) > 0
		):
			return
	# Ordinary navigation is understated in the standard GDC UI bank.
	# Keep legacy bindings/stock behavior identical, and primary actions distinct.
	var cue := &"ui_select" if interface_preview_active() and not confirmation else &"ui_confirm"
	play_event(&"ui_confirm", scope, 1.0, cue)


func _focus_ui(button_ref: WeakRef) -> void:
	var button: BaseButton = button_ref.get_ref() as BaseButton
	if not is_instance_valid(button) or not button.is_inside_tree():
		return
	if button.disabled or not button.has_focus() or button.is_hovered() or button.button_pressed:
		return
	if Engine.get_process_frames() <= _ui_confirm_frame + 1:
		return
	_play_ui(&"ui_select", button)


func _play_ui(event_id: StringName, button: BaseButton) -> void:
	if not button.is_inside_tree():
		return
	# A rebuilt panel must not cut off its confirmation; the screen owns UI tails.
	var screen: Node = button.get_tree().current_scene
	play_event(event_id, screen if is_instance_valid(screen) else button)


# Explicit gateway also works when SceneTree regression scripts preload presentation code
# before autoload names are registered. No gameplay state or file paths cross this boundary.
static func play(event_id: StringName, scope: Node, gain := 1.0) -> bool:
	if not is_instance_valid(scope) or not scope.is_inside_tree():
		return false
	var service: Node = scope.get_node_or_null("/root/Sfx")
	return service.play_event(event_id, scope, gain) if service != null else false


static func bind_ui(button: BaseButton, confirmation := true) -> void:
	var bind := func():
		var service: Node = button.get_node_or_null("/root/Sfx")
		if service != null:
			service.bind_button(button, confirmation)
	if button.is_node_ready():
		bind.call()
	else:
		button.ready.connect(bind, CONNECT_ONE_SHOT)


func _exit_tree() -> void:
	stop_all()


static func loop_event(event_id: StringName, scope: Node, player: AudioStreamPlayer) -> Resource:
	var service = scope.get_node_or_null("/root/Sfx")
	var event: Resource = service.event_for(event_id) if service != null else null
	if event == null or not event.enabled or event.streams.is_empty() or event.streams[0] == null:
		return null
	var key := player.get_instance_id()
	if not service._loop_voices.has(key):
		player.tree_exiting.connect(service._forget_loop.bind(key), CONNECT_ONE_SHOT)
	service._loop_voices[key] = {"player": weakref(player), "scope": weakref(scope), "event": event_id}
	service._apply_loop(player, event)
	return event


func _forget_loop(key: int) -> void:
	_loop_voices.erase(key)


func _apply_loop(player: AudioStreamPlayer, event: Resource) -> void:
	var stream: AudioStream = event.streams[0].duplicate()
	if stream is AudioStreamWAV:
		stream.loop_begin = 0
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	elif stream is AudioStreamOggVorbis or stream is AudioStreamMP3:
		stream.loop = true
	player.stream = stream
	player.bus = &"SFX"
	player.pitch_scale = event.pitch_scale
