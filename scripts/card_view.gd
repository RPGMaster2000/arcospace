@tool
extends Button

const HoloMotion = preload("res://scripts/ui/holographic/motion.gd")
const SignalAccent = preload("res://scripts/ui/battle_signal.gd")
const TITLE_PRICE_CLEARANCE := 120.0
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Display = preload("res://assets/fonts/ui/aerospace_display.tres")
const Typography = preload("res://scripts/ui/holographic/typography.gd")
const CardProjection = preload("res://scripts/ui/holographic/card_projection.gd")
const PerspectiveShader = preload("res://shaders/card_perspective.gdshader")

const Sound = preload("res://scripts/audio/sfx.gd")

# RESPONSIBILITY: Display a card resource in the editor and at runtime.
# DOES NOT: Apply effects or draw cards.

signal discard_requested
const Motifs = preload("res://scripts/ui/card_motifs.gd")
const Summary = preload("res://scripts/ui/card_face_text.gd")
const ThemeStyle = preload("res://scripts/ui/card_theme.gd")
const DeckBack = preload("res://scripts/ui/battle_deck_visual.gd")
const ART_TOP := 68.0
const BODY_TOP := 131.0
const INK := Color("edf4fa")
const TIER_THREE_INK := Color("f4d58a")
var family_tint := Color.WHITE
# Optional title for a read-only enemy reveal; never stored on CardData.
var display_title := ""
var footer_visual_height := 28.0
var preview_selected := false
var affordable := true
var _affordability_ink := 1.0:
	set(value):
		if _affordability_ink == value: return
		_affordability_ink = value
		if not is_node_ready(): return
		for state in ["normal", "disabled", "hover", "pressed"]:
			var box := get_theme_stylebox(state) as Holo.Frame
			if box != null:
				ThemeStyle.shade_affordability(box, presentation_settings.card_base_color, family_tint, value,
					interaction_selected or preview_selected or interaction_hovered or state in ["hover", "pressed"])
				if aerospace_face: _ink_aerospace(box)
var trap_back: Control
var compact_effect_copy := false
var armed := false
var storm_active := false
var storm_color := Color(0.15, 0.55, 1.0)
var theme_stamp := ""
var _rarity_identity := ""
var _rarity_plate: Panel
var _sweep := 0.0:
	set(value):
		_sweep = value
		queue_redraw()
## TUNE: Shared normal-card text and read-only inspection settings.
@export var presentation_settings: Resource = preload("res://resources/card_presentation.tres")
@export var visual_settings: Resource = preload("res://resources/visual/alpha_visual_settings.tres")
var interaction_tween: Tween
var interaction_hovered: bool = false
var interaction_selected: bool = false
var inspection_enabled: bool = true
var hold_input: Node
var discard_target_height: float = 44.0
var streamlined_face := false
var recovery_face := false
var angular_face := true
var aerospace_face := true
var aerospace_depth := 0.78
var aerospace_edge := 0.88
var _stock_title_font: Font
var _stock_cost_font: Font
var _stock_cost_size: int
var _stock_cost_rect: Rect2
var _stock_icon_position: Vector2
var _title_price_clearance := TITLE_PRICE_CLEARANCE
var _recovery_readout: Label
var _recovery_caption: Label
var _recovery_text := ""
var _stock_body_font: Font
var _compact_finish := false
var _exo_card_titles := false
var _inner_margin := 15.0
var _pose_angle := 0.0
var _lens := Vector2(0, 1)
var _projected_material: ShaderMaterial
var _hand_center_x := INF
var _copied_hinge := INF
var _read_only_face := false
var _collection_footer := 0.0


## Static collection/inspection faces use the same production recipe as the hand.
## Set before entering the tree to avoid a transient legacy face.
func use_collection_face(footer := 0.0) -> void:
	var design = preload("res://resources/presentation/battle_interface.tres")
	_read_only_face = true
	inspection_enabled = false
	streamlined_face = design.streamlined_hand
	angular_face = design.streamlined_hand
	aerospace_face = design.aerospace
	aerospace_depth = design.card_depth
	aerospace_edge = design.card_edge
	_compact_finish = streamlined_face and design.tactical_polish
	_exo_card_titles = design.exo_card_titles
	_inner_margin = design.card_padding
	_collection_footer = footer
	_pose_angle = 0.0
	if is_node_ready():
		refresh_card()
		$DiscardButton.hide()
		_fit_perspective()


## Animated and revealed cards use the exact same face recipe as the hand.
## Copy the presentation only, never input state, armed secrecy or perspective.
func adopt_face(source: Control, preserve_pose := false) -> void:
	if not is_instance_valid(source): return
	_read_only_face = true
	inspection_enabled = false
	presentation_settings = source.presentation_settings
	visual_settings = source.visual_settings
	streamlined_face = source.streamlined_face
	angular_face = source.angular_face
	aerospace_face = source.aerospace_face
	aerospace_depth = source.aerospace_depth
	aerospace_edge = source.aerospace_edge
	_compact_finish = source._compact_finish
	_exo_card_titles = source._exo_card_titles
	_inner_margin = source._inner_margin
	discard_target_height = source.discard_target_height
	_pose_angle = source._pose_angle if preserve_pose else 0.0
	_copied_hinge = source._projection_hinge_x() if preserve_pose else INF
	if is_node_ready():
		refresh_card()
		$DiscardButton.hide()
		_fit_perspective()


func set_hand_face(streamlined: bool, recovering: bool, recovery := "", angular := true,
		aerospace := true, depth := 0.78, edge := 0.88, polish := false, padding := 15.0,
		angle := 0.0, exo_titles := false) -> void:
	var compact_finish := streamlined and polish
	if (streamlined_face == streamlined and recovery_face == recovering and angular_face == angular
		and aerospace_face == aerospace and is_equal_approx(aerospace_depth, depth) and is_equal_approx(aerospace_edge, edge)
		and _compact_finish == compact_finish and _inner_margin == padding and _pose_angle == angle and _exo_card_titles == exo_titles):
		if compact_finish and recovering and _recovery_text != recovery:
			_recovery_text = recovery
			_sync_compact_recovery()
		return
	if _compact_finish and recovery_face and (not compact_finish or not recovering):
		# Restore visibility before refresh_card rebuilds the ordinary face.
		for child in [$TitleLabel, $CostLabel, $ResourceIcon, $TierLabel]:
			child.show()
		$DiscardButton.remove_theme_font_override("font")
		if is_instance_valid(_recovery_caption): _recovery_caption.hide()
	_recovery_text = recovery
	streamlined_face = streamlined
	recovery_face = recovering
	angular_face = angular
	aerospace_face = aerospace
	aerospace_depth = depth
	aerospace_edge = edge
	_compact_finish = compact_finish
	_exo_card_titles = exo_titles
	_inner_margin = padding
	_pose_angle = angle if compact_finish else 0.0
	$DiscardButton.visible = not streamlined or recovering
	refresh_card()
	set_armed(armed)
	$DescriptionLabel.visible = not recovering
	if compact_finish and recovering:
		_sync_compact_recovery()
	elif recovering:
		if not is_instance_valid(_recovery_readout):
			_recovery_readout = Label.new()
			_recovery_readout.name = "RecoveryValue"
			_recovery_readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_recovery_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_recovery_readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_recovery_readout.add_theme_font_size_override("font_size", 25)
			_recovery_readout.position = Vector2(8, 77)
			_recovery_readout.size = Vector2(182, 149)
			add_child(_recovery_readout)
		_recovery_readout.text = recovery
		_recovery_readout.remove_theme_font_override("font")
		_recovery_readout.add_theme_font_size_override("font_size", 25)
		_recovery_readout.position = Vector2(8, 77)
		_recovery_readout.size = Vector2(182, 149)
		_recovery_readout.add_theme_color_override("font_color", DeckBack.TRAP_INK if armed else family_tint)
		_recovery_readout.show()
		if not armed:
			$ArtPlaceholder.hide()
			$FullCardArt.hide()
	else:
		if is_instance_valid(_recovery_readout): _recovery_readout.hide()
	_fit_perspective()


## A recovery face is a mode of the same card, not a second legacy card.
## The existing Button retains its hit target; the refund appears exactly once.
func _sync_compact_recovery() -> void:
	if not _compact_finish or not recovery_face or not is_node_ready(): return
	if not is_instance_valid(_recovery_readout):
		_recovery_readout = Label.new()
		_recovery_readout.name = "RecoveryValue"
		_recovery_readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_recovery_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_recovery_readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(_recovery_readout)
	if not is_instance_valid(_recovery_caption):
		_recovery_caption = Label.new()
		_recovery_caption.name = "RecoveryCaption"
		_recovery_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_recovery_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_recovery_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(_recovery_caption)
	var present: bool = card_data != null
	var ink: Color = DeckBack.TRAP_INK if armed else family_tint
	$TitleLabel.visible = present and not armed
	$ResourceIcon.visible = present and not armed
	$CostLabel.hide()
	$TierLabel.hide()
	$DescriptionLabel.hide()
	$ArtPlaceholder.hide()
	$FullCardArt.hide()
	if is_instance_valid(_rarity_plate): _rarity_plate.hide()
	if is_instance_valid(trap_back):
		# The opaque legacy back and its lightning glyph must not sit behind
		# the recovery readout. Keep the trap identity private in this mode.
		trap_back.hide()
	_recovery_caption.text = "ARMED TRAP" if armed else "RECOVER"
	_recovery_caption.position = Vector2(_inner_margin, 12.0 if armed else 82.0)
	_recovery_caption.size = Vector2(198.0 - 2.0 * _inner_margin, 44.0 if armed else 27.0)
	_recovery_caption.add_theme_font_override("font", Typography.face(Typography.Heading))
	_recovery_caption.add_theme_font_size_override("font_size", 21 if armed else 17)
	_recovery_caption.add_theme_color_override("font_color", ink.lerp(Color.WHITE, 0.48))
	_recovery_caption.visible = present
	_recovery_readout.text = "Disarm\nNo refund" if armed else _recovery_text
	_recovery_readout.position = Vector2(_inner_margin, 112.0)
	_recovery_readout.size = Vector2(198.0 - 2.0 * _inner_margin, 112.0)
	_recovery_readout.add_theme_font_override("font", Typography.face(Typography.Price))
	_recovery_readout.add_theme_font_size_override("font_size", 28)
	_recovery_readout.add_theme_color_override("font_color", ink.lerp(Color.WHITE, 0.40))
	_recovery_readout.visible = present
	$DiscardButton.text = "Disarm Trap" if armed else "Discard"
	$DiscardButton.add_theme_font_override("font", Typography.face(Typography.Heading))
	$DiscardButton.add_theme_font_size_override("font_size", 18)
	$DiscardButton.add_theme_color_override("font_color", INK)
	$DiscardButton.add_theme_color_override("font_disabled_color", INK.darkened(0.25))
	if armed:
		tooltip_text = "End turn. Draw a replacement. No refund."
		$DiscardButton.tooltip_text = tooltip_text
	apply_card_theme()
	queue_redraw()


@export var card_data: Resource:
	set(value):
		if card_data != null and card_data.changed.is_connected(refresh_card):
			card_data.changed.disconnect(refresh_card)
		if card_data != value and is_instance_valid(hold_input):
			hold_input.cancel()
		card_data = value
		if card_data != null:
			card_data.changed.connect(refresh_card)
		if is_node_ready():
			refresh_card()


func _ready() -> void:
	_stock_title_font = $TitleLabel.get_theme_font("font")
	_stock_cost_font = $CostLabel.get_theme_font("font")
	_stock_cost_size = $CostLabel.get_theme_font_size("font_size")
	_stock_cost_rect = $CostLabel.get_rect()
	_stock_icon_position = $ResourceIcon.position
	_stock_body_font = $DescriptionLabel.get_theme_font("font")
	set_notify_transform(true)
	$DiscardButton.pressed.connect(_on_discard_pressed)
	# The whole hand fades on turn changes; avoid an instant disabled-text jump.
	$DiscardButton.add_theme_color_override(
		"font_disabled_color", $DiscardButton.get_theme_color("font_color")
	)
	refresh_card()
	if _read_only_face: $DiscardButton.hide()
	if not Engine.is_editor_hint():
		mouse_entered.connect(func(): set_interaction_emphasis(true, false))
		mouse_exited.connect(func(): set_interaction_emphasis(false, false))
		focus_entered.connect(func(): set_interaction_emphasis(true, false))
		focus_exited.connect(func(): set_interaction_emphasis(false, false))
		button_down.connect(func(): set_interaction_emphasis(true, true))
		button_up.connect(func(): set_interaction_emphasis(is_hovered(), false))
	if not Engine.is_editor_hint() and inspection_enabled:
		hold_input = preload("res://scripts/ui/card_hold.gd").new()
		add_child(hold_input)
		hold_input.bind_card(self, self, presentation_settings, $DiscardButton)


func set_interaction_emphasis(hovered: bool, selected: bool) -> void:
	if Engine.is_editor_hint() or not is_node_ready() or not is_inside_tree():
		return
	if selected and not interaction_selected and card_data != null and not disabled:
		Sound.play(&"card_select", self)
	if selected and not interaction_selected and card_data != null and card_data.tier == 3:
		_play_rarity_sweep()
	interaction_hovered = hovered and card_data != null
	interaction_selected = selected and card_data != null
	if interaction_tween != null and interaction_tween.is_valid():
		interaction_tween.kill()
	var art: Control = $ArtPlaceholder
	art.pivot_offset = art.size * 0.5
	var zoom: float = (
		visual_settings.card_selected_scale
		if interaction_selected
		else (visual_settings.card_hover_scale if interaction_hovered else 1.0)
	)
	var elevation: float = visual_settings.card_hover_elevation if interaction_hovered else 0.0
	# Retain shared hover/press zoom. Compact motifs reserve space for its
	# maximum expansion and elevation when their resting size is fitted.
	var duration := HoloMotion.duration(
		visual_settings.card_selected_duration if selected else visual_settings.card_hover_duration)
	if duration == 0.0:
		art.scale = Vector2.ONE
		art.position.y = ART_TOP
	else:
		interaction_tween = create_tween().set_parallel(true)
		interaction_tween.set_trans(Holo.DEFAULT.transition).set_ease(Holo.DEFAULT.easing)
		interaction_tween.tween_property(art, "scale", Vector2.ONE * zoom, duration)
		interaction_tween.tween_property(art, "position:y", ART_TOP - elevation, duration)
	apply_card_theme()


func _on_discard_pressed() -> void:
	if not Engine.is_editor_hint():
		discard_requested.emit()


func _gui_input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or card_data == null:
		return
	if (
		event is InputEventMouseButton
		and not armed
		and event.button_index == MOUSE_BUTTON_RIGHT
		and event.pressed
	):
		accept_event()
		discard_requested.emit()


# The first line clears the price. Condense an exceptional long opening word
# horizontally so the title can wrap on a word boundary at the same height.
func title_text(name: String) -> String:
	var title := name.trim_suffix("++").trim_suffix("+")
	var font: Font = $TitleLabel.get_theme_font("font")
	var font_size: int = $TitleLabel.get_theme_font_size("font_size")
	var words := title.split(" ")
	var opening := font.get_string_size(words[0].to_upper() if aerospace_face else words[0], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var width := minf(1.0, _title_price_clearance / maxf(opening, 1.0))
	$TitleLabel.scale = Vector2(width, 1.0)
	var first := ""
	while not words.is_empty():
		var next: String = first + (" " if not first.is_empty() else "") + words[0]
		if not first.is_empty() and font.get_string_size(next.to_upper() if aerospace_face else next, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x * width > _title_price_clearance:
			break
		first = next
		words.remove_at(0)
	var second := " ".join(words)
	if _compact_finish:
		# Center both title lines in a dedicated column to the left of the cost.
		var second_width := font.get_string_size(second.to_upper() if aerospace_face else second, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		width = minf(width, _title_price_clearance / maxf(1.0, second_width))
		$TitleLabel.scale = Vector2(width, 1.0)
		$TitleLabel.size.x = _title_price_clearance / width
	return first + ("\n" + second if not second.is_empty() else "")


func refresh_card() -> void:
	queue_redraw()
	set_process(false)  # No continuous rarity animation across the whole hand.
	var heading_font := Typography.face(Typography.Reserve if _exo_card_titles else Typography.Heading) if _compact_finish else (Display if aerospace_face else _stock_title_font)
	$TitleLabel.add_theme_font_override("font", heading_font)
	$TitleLabel.uppercase = aerospace_face
	var cost_font := Typography.face(Typography.Price) if _compact_finish else (Display if aerospace_face else _stock_cost_font)
	var cost_size := 27 if _compact_finish else (26 if aerospace_face else _stock_cost_size)
	$CostLabel.add_theme_font_override("font", cost_font)
	$CostLabel.add_theme_font_size_override("font_size", cost_size)
	$TitleLabel.add_theme_font_size_override(
		"font_size", (20 if _exo_card_titles else 22) if _compact_finish else presentation_settings.card_title_font_size
	)
	$CostLabel.scale = Vector2.ONE
	$CostLabel.text = ""
	$CostLabel.position = _stock_cost_rect.position
	$CostLabel.size = _stock_cost_rect.size
	$ResourceIcon.position = _stock_icon_position
	_title_price_clearance = TITLE_PRICE_CLEARANCE
	if aerospace_face:
		var second_line: float = ($TitleLabel.position.y + heading_font.get_height($TitleLabel.get_theme_font_size("font_size"))
			+ $TitleLabel.get_theme_constant("line_spacing"))
		var cost_height := ceilf(cost_font.get_height(cost_size))
		$CostLabel.position.y = minf(_stock_cost_rect.position.y, second_line - cost_height)
		$CostLabel.size.y = cost_height
	$DescriptionLabel.add_theme_font_override("font", Typography.face(Typography.Body) if _compact_finish else _stock_body_font)
	$DescriptionLabel.add_theme_font_size_override("font_size", 22 if _compact_finish
		else presentation_settings.compact_description_font_size + (2 if aerospace_face and streamlined_face else 0))
	$DiscardButton.add_theme_font_size_override(
		"font_size", presentation_settings.discard_button_font_size
	)
	$DiscardButton.offset_top = 294.0 - discard_target_height
	$DiscardButton.offset_bottom = 294.0
	$DiscardButton.custom_minimum_size.y = discard_target_height
	# Recover text space by compressing the illustration before the touch
	# footer grows. Keep body typography and the full discard hit target.
	var art_reduction := clampf(discard_target_height - 45.0, 0.0, 35.0)
	$DescriptionLabel.offset_top = BODY_TOP - art_reduction
	$DescriptionLabel.offset_bottom = (294.0 if streamlined_face and not recovery_face else $DiscardButton.offset_top) - Holo.DEFAULT.compact_padding
	$DescriptionLabel.clip_text = false
	$DescriptionLabel.max_lines_visible = -1
	$DescriptionLabel.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	$TitleLabel.clip_text = false
	$TitleLabel.max_lines_visible = 2
	$TitleLabel.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	for art in [$ArtPlaceholder, $FullCardArt]:
		art.position = Vector2(12, ART_TOP)
		art.size = Vector2(174, 56 - art_reduction)
	_fit_compact_face()
	fit_placeholder_art()
	$TierLabel.position.y = ART_TOP + 56 - art_reduction - 19.0
	if card_data == null:
		_rarity_identity = ""
		if is_instance_valid(_rarity_plate): _rarity_plate.hide()
		if not Engine.is_editor_hint(): HoloMotion.stop(self, &"rarity")
		_sweep = 0.0
		$TitleLabel.text = "Empty slot"
		$TierLabel.text = ""
		$CostLabel.text = ""
		$DescriptionLabel.text = ""
		$FullCardArt.hide()
		$ArtPlaceholder/EffectMotif.hide()
		$ArtPlaceholder/Ship.show()
		$ArtPlaceholder/Accent.show()
		tooltip_text = ""
		$DiscardButton.disabled = true
		$DiscardButton.text = "Discard"
		_sync_compact_recovery()
		return
	var payable: int = card_data.payable_cost()
	$CostLabel.text = str(payable) + ("↓" if payable < card_data.cost else ("↑" if payable > card_data.cost else ""))
	_fit_price_header(cost_font, cost_size)
	# A previously long title must not keep the reused Label's minimum width.
	$TitleLabel.text = ""
	$TitleLabel.text = title_text(display_title if not display_title.is_empty() else card_data.card_name)
	$TierLabel.text = (
		("T%d " % card_data.tier if card_data.tier > 1 else "")
		+ "+".repeat(card_data.upgrade_level)
	)
	var rarity_id := "%s/%d" % [card_data.identity_key(), card_data.upgrade_level]
	if rarity_id != _rarity_identity:
		_rarity_identity = rarity_id
		if not Engine.is_editor_hint(): HoloMotion.stop(self, &"rarity")
		_sweep = 0.0
		if card_data.tier == 3: _play_rarity_sweep()
	var rarity_tint := TIER_THREE_INK if card_data.tier == 3 else Holo.DEFAULT.rarity_two
	$TierLabel.add_theme_color_override("font_color", rarity_tint)
	if card_data.tier > 1:
		if not is_instance_valid(_rarity_plate) or _rarity_plate.get_meta("tier", 0) != card_data.tier:
			var badge := Holo.frame("status", rarity_tint)
			badge.details = 0
			badge.cut = 3.0
			if not is_instance_valid(_rarity_plate):
				_rarity_plate = Holo.plate($TierLabel, badge, Vector2(3, -2))
			else:
				_rarity_plate.add_theme_stylebox_override("panel", badge)
			_rarity_plate.set_meta("tier", card_data.tier)
		_rarity_plate.show()
	elif is_instance_valid(_rarity_plate):
		_rarity_plate.hide()
	$CostLabel.tooltip_text = "Pay %d (printed %d)" % [payable, card_data.cost] if payable != card_data.cost else ""
	var available: float = $DescriptionLabel.offset_bottom - $DescriptionLabel.offset_top
	var copy := Summary.fit(card_data, $DescriptionLabel, available)
	if _collection_footer > 0.0:
		# Preserve effect copy above the collection metadata, even on dense cards.
		for font_size in range($DescriptionLabel.get_theme_font_size("font_size") - 1, 13, -1):
			if Summary._height(copy.text, $DescriptionLabel) <= available: break
			$DescriptionLabel.add_theme_font_size_override("font_size", font_size)
			copy = Summary.fit(card_data, $DescriptionLabel, available)
	$DescriptionLabel.text = copy.text
	compact_effect_copy = copy.compact
	var artwork: Variant = (
		card_data.get_meta("card_art") if card_data.has_meta("card_art") else null
	)
	$FullCardArt.texture = artwork if artwork is Texture2D else null
	$FullCardArt.visible = $FullCardArt.texture != null
	$ArtPlaceholder.visible = not $FullCardArt.visible
	family_tint = presentation_settings.family_color(card_data.family)
	var motif: Texture2D = Motifs.texture_for(card_data)
	$ArtPlaceholder/EffectMotif.texture = motif
	$ArtPlaceholder/EffectMotif.visible = motif != null and not $FullCardArt.visible
	var motif_view: TextureRect = $ArtPlaceholder/EffectMotif
	motif_view.modulate = family_tint.lerp(Color.WHITE, 0.34) if _compact_finish else family_tint
	motif_view.pivot_offset = motif_view.size * 0.5
	# The old 1.34x enlargement was larger than the clipped 56px art area.
	var max_zoom: float = maxf(1.0, maxf(visual_settings.card_hover_scale, visual_settings.card_selected_scale))
	var max_lift: float = maxf(0.0, visual_settings.card_hover_elevation)
	var room: float = maxf(1.0, $ArtPlaceholder.size.y - 6.0 - 2.0 * max_lift)
	var fit := minf(1.0, room / (maxf(1.0, motif_view.size.y) * max_zoom))
	motif_view.scale = Vector2.ONE * (fit if _compact_finish else (1.14 if aerospace_face else 1.0))
	$ArtPlaceholder/Ship.visible = motif == null
	$ArtPlaceholder/Accent.visible = motif == null
	for icon in $ResourceIcon.get_children():
		icon.kind = icon.name.to_lower()
		icon.visible = icon.kind == card_data.family
		icon.ink = family_tint
	$ThemeWash.texture = ThemeStyle.wash(family_tint)
	$ArtPlaceholder/Backdrop.color = Color("060d15").lerp(family_tint, 0.045)
	if aerospace_face:
		$ArtPlaceholder/Backdrop.color = Color("07131b").lerp(family_tint, 0.045 if _compact_finish else 0.12 * aerospace_depth)
	$ArtPlaceholder/Accent.default_color = Color(family_tint, 0.6)
	$CostRule.default_color = Color(family_tint, 0.9)
	$CostLabel.add_theme_color_override("font_color", family_tint if affordable else Holo.DEFAULT.warning)
	for node in [$TitleLabel, $DescriptionLabel]:
		node.add_theme_color_override("font_color", INK)
	apply_card_theme()
	$DiscardButton.text = (
		"Discard +%d %s" % [floori(card_data.cost / 3.0), card_data.family.capitalize()]
	)
	$DiscardButton.tooltip_text = (
		"Discard · Recover %d %s" % [floori(card_data.cost / 3.0), card_data.family.capitalize()]
	)
	var footer: StyleBoxFlat = $DiscardButton.get_theme_stylebox("normal").duplicate()
	footer_visual_height = maxf(
		28,
		(
			$DiscardButton.get_theme_font("font").get_height(
				presentation_settings.discard_button_font_size
			)
			+ 6
		)
	)
	footer.bg_color = Color.TRANSPARENT
	footer.set_border_width_all(0)
	footer.expand_margin_bottom = -3  # Paint inside the frame; retain the full input rect.
	footer.content_margin_top = maxf(0, discard_target_height - footer_visual_height)
	footer.content_margin_bottom = Holo.DEFAULT.related_gap
	$DiscardButton.add_theme_stylebox_override("normal", footer)
	$DiscardButton.add_theme_stylebox_override("disabled", footer)
	var highlighted: StyleBoxFlat = footer.duplicate()
	highlighted.bg_color = Color(0.12, 0.20, 0.26, 0.5)
	$DiscardButton.add_theme_stylebox_override("hover", highlighted)
	$DiscardButton.add_theme_stylebox_override("pressed", highlighted)
	var footer_focus: StyleBoxFlat = footer.duplicate()
	footer_focus.border_color = Color(family_tint, 0.6)
	footer_focus.set_border_width_all(1)
	$DiscardButton.add_theme_stylebox_override("focus", footer_focus)
	$DiscardButton.add_theme_color_override("font_color", family_tint)
	$DiscardButton.add_theme_color_override("font_disabled_color", family_tint.darkened(0.25))
	tooltip_text = (
		(display_title if not display_title.is_empty() else card_data.card_name)
		+ "\n"
		+ preload("res://scripts/cards/card_data.gd").describe_effects(card_data.effects)
	)
	if card_data.play_again:
		tooltip_text += "\nExtra action used." if card_data.get_meta("tactical_extra_spent", false) else "\nPlay again."
	if card_data.get_meta("planetary_copy", false):
		tooltip_text = (display_title if not display_title.is_empty() else card_data.card_name) + "\n" + Summary.card_text(card_data)
		if card_data.effects.has("trap"): tooltip_text += "\nReacts to card actions, not automatic volleys."
		if inspection_enabled: tooltip_text += "\nHold / I / middle-click: inspect"
		tooltip_text += "\nRight-click: discard"
	else:
		tooltip_text += "\nHold / I / middle-click: inspect · Right-click: discard"
	_sync_compact_recovery()
	if _projected_material != null: _inherit_projection(self)


# A cost is a complete, right-aligned readout, including any price modifier.
# Measure the real glyphs before placing the icon and title; never let Label's
# minimum size push the number past the right edge of a projected card.
func _fit_price_header(font: Font, preferred_size: int) -> void:
	var cost: Label = $CostLabel
	var icon: Control = $ResourceIcon
	var right := _stock_cost_rect.end.x
	var slot_width := _stock_cost_rect.size.x
	if _compact_finish:
		right = 198.0 - maxf(12.0, _inner_margin)
		slot_width = 42.0
	var font_size := preferred_size
	while font_size > 16 and font.get_string_size(cost.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > slot_width:
		font_size -= 1
	cost.add_theme_font_size_override("font_size", font_size)
	var measured := maxf(cost.get_minimum_size().x, font.get_string_size(cost.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	var local_width := maxf(1.0, measured)
	var fit := minf(1.0, slot_width / local_width)
	cost.scale = Vector2(fit, 1.0)
	cost.size = Vector2(local_width, maxf(cost.get_minimum_size().y, font.get_height(font_size)))
	cost.position.x = right - local_width * fit
	if not _compact_finish:
		# Keep the existing fixed legacy icon/title columns. A short price
		# can use the full slot; longer prices stay right-anchored within it.
		return
	# Keep the full label and its family icon clear of the angular top edge.
	cost.position.y = maxf(9.0, cost.position.y)
	var icon_width := 34.0 * icon.scale.x
	icon.position.x = cost.position.x - icon_width - 5.0
	icon.position.y = cost.position.y + (cost.size.y - 34.0 * icon.scale.y) * 0.5
	_title_price_clearance = minf(TITLE_PRICE_CLEARANCE, maxf(48.0, icon.position.x - _inner_margin - 5.0))


func _fit_compact_face() -> void:
	var pad := _inner_margin if _compact_finish else 14.0
	$TitleLabel.offset_left = pad
	$TitleLabel.offset_right = 198.0 - pad
	$TitleLabel.offset_top = 8.0 if _compact_finish else 11.0
	$TitleLabel.offset_bottom = 64.0 if _compact_finish else 58.0
	$TitleLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if _compact_finish else HORIZONTAL_ALIGNMENT_LEFT
	$TitleLabel.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if _compact_finish else VERTICAL_ALIGNMENT_TOP
	$DescriptionLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if _compact_finish else HORIZONTAL_ALIGNMENT_LEFT
	$DescriptionLabel.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if _compact_finish else VERTICAL_ALIGNMENT_TOP
	$DescriptionLabel.offset_left = pad
	$DescriptionLabel.offset_right = 198.0 - pad
	$ArtPlaceholder/Backdrop.visible = true
	for line in ["Grid0", "Grid1", "Grid2", "Grid3"]:
		$ArtPlaceholder.get_node(line).visible = not _compact_finish
	$CostRule.visible = not _compact_finish
	$ResourceIcon.scale = Vector2.ONE * (0.50 if _compact_finish else 0.46)
	if _compact_finish:
		$TitleLabel.offset_right = pad + TITLE_PRICE_CLEARANCE
		$DescriptionLabel.offset_top = 132.0
		$DescriptionLabel.offset_bottom = 294.0 - pad - _collection_footer
		$ArtPlaceholder.offset_bottom = 124.0


## Common resting/recovery face and layout for space and planetary combat.
func set_battle_hand_face(design: Resource, streamlined: bool, recovering: bool, recovery: String, motion: bool) -> void:
	set_hand_face(streamlined, recovering, recovery, design.streamlined_hand,
		design.aerospace, design.card_depth, design.card_edge, design.tactical_polish,
		design.card_padding, design.hand_lean if motion else 0.0, design.exo_card_titles)

func fit_battle_hand_card(scale_factor: float, at: Vector2, center_x: float) -> void:
	scale = Vector2.ONE * scale_factor
	position = at
	set_hand_hinge(center_x)
	discard_target_height = presentation_settings.discard_button_height / scale_factor
	$DiscardButton.add_theme_font_size_override("font_size", roundi(presentation_settings.discard_button_font_size / scale_factor))
	if card_data != null: refresh_card()

func set_hand_hinge(center_x: float) -> void:
	_hand_center_x = center_x
	if _projected_material != null: _update_projection_transform()


func _projection_hinge_x() -> float:
	if is_finite(_copied_hinge): return _copied_hinge
	if not is_finite(_hand_center_x): return size.x * 0.5
	return (get_transform().affine_inverse() * Vector2(_hand_center_x, position.y)).x


func _has_point(point: Vector2) -> bool:
	var flat := CardProjection.unproject(point, size, _lens, _projection_hinge_x()) if material == _projected_material and _projected_material != null else point
	return Rect2(Vector2.ZERO, size).has_point(flat)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and _projected_material != null and material == _projected_material:
		_update_projection_transform()


func _fit_perspective() -> void:
	var angle := 0.0 if preview_selected or (interaction_selected and not recovery_face) else _pose_angle
	_lens = CardProjection.coefficients(angle)
	if is_zero_approx(angle):
		if _projected_material != null and material == _projected_material: material = null
		return
	if _projected_material == null:
		_projected_material = ShaderMaterial.new()
		_projected_material.shader = PerspectiveShader
	_inherit_projection(self)
	_projected_material.set_shader_parameter("lean", _lens)
	_projected_material.set_shader_parameter("card_size", size)
	_update_projection_transform()
	material = _projected_material


func _inherit_projection(item: CanvasItem) -> void:
	for child in item.get_children(true):
		if child is CanvasItem and child.material == null:
			child.use_parent_material = true
			_inherit_projection(child)


func _update_projection_transform() -> void:
	var pose := get_global_transform()
	_projected_material.set_shader_parameter("card_origin", pose.origin)
	_projected_material.set_shader_parameter("card_x", pose.x)
	_projected_material.set_shader_parameter("card_y", pose.y)
	_projected_material.set_shader_parameter("hinge_x", _projection_hinge_x())


func set_playable(playable: bool, can_afford: int = -1, feedback: bool = false) -> void:
	disabled = not playable
	var previous := affordable
	affordable = bool(int(playable) if can_afford < 0 else can_afford)
	# Dim the surface and ink moderately; preserve readable rules and discard.
	self_modulate = Color.WHITE
	for path in ["TitleLabel", "TierLabel", "DescriptionLabel"]:
		get_node(path).modulate = Color.WHITE if affordable or _compact_finish else Color(0.87, 0.89, 0.93)
	for path in ["CostLabel", "CostRule"]:
		get_node(path).modulate = Color.WHITE if affordable else Color(0.71, 0.72, 0.74)
	$CostLabel.add_theme_color_override("font_color", family_tint if affordable else Holo.DEFAULT.warning)
	var seconds := HoloMotion.duration(Holo.DEFAULT.selection_seconds)
	var wash := Color.WHITE if affordable else Color(1, 1, 1, 0.35)
	var art := Color.WHITE if affordable else Color(0.48, 0.50, 0.55)
	if feedback and previous != affordable and seconds > 0.0:
		var tween := HoloMotion.start(self, &"affordability").set_parallel()
		tween.tween_property(self, "_affordability_ink", float(affordable), seconds)
		tween.tween_property($ThemeWash, "modulate", wash, seconds)
		for surface in [$ArtPlaceholder, $FullCardArt]:
			tween.tween_property(surface, "modulate", art, seconds)
		if affordable:
			SignalAccent.sweep($CostLabel, family_tint, 0.24)
	elif not feedback or not has_meta(&"holo_affordability"):
		HoloMotion.stop(self, &"affordability")
		$ThemeWash.modulate = wash
		$ArtPlaceholder.modulate = art
		$FullCardArt.modulate = art
		_affordability_ink = float(affordable)
	apply_card_theme()


func pulse_draw() -> void:
	if card_data == null: return
	var ink: Color = Holo.DEFAULT.rarity_three if card_data.tier == 3 else (
		Holo.DEFAULT.rarity_two if card_data.tier == 2 else family_tint)
	SignalAccent.sweep(self, ink,
		HoloMotion.duration(0.23, card_data.tier > 1))
	if card_data.tier == 3: _play_rarity_sweep()


func fit_placeholder_art() -> void:
	# Retain main's original primitive placeholder on its 174×74 design surface.
	# Canvas clipping is axis-aligned and does not follow the common hand
	# perspective shader. Compact art already fits its local region explicitly.
	$ArtPlaceholder.clip_contents = not _compact_finish
	for child in $ArtPlaceholder.get_children():
		if child == $ArtPlaceholder/EffectMotif:
			continue
		child.scale = Vector2($ArtPlaceholder.size.x / 174.0, $ArtPlaceholder.size.y / 74.0)


func set_preview_selected(active: bool) -> void:
	# The existing tactical preview owns raising, z-order and restoration.
	preview_selected = active
	_fit_perspective()
	if not active:
		set_interaction_emphasis(is_hovered(), false)
	apply_card_theme()


func apply_card_theme() -> void:
	if not is_node_ready():
		return
	var selected := interaction_selected or preview_selected
	var stamp := str(
		[
			family_tint,
			presentation_settings.card_base_color,
			selected,
			interaction_hovered,
			affordable,
			storm_active,
			storm_color,
			streamlined_face,
			recovery_face,
			armed if recovery_face and _compact_finish else false,
			angular_face,
			aerospace_face,
			aerospace_depth,
			aerospace_edge,
			_compact_finish,
			card_data.tier if card_data != null else 1,
			card_data != null and card_data.effects.has("trap")
		]
	)
	if stamp == theme_stamp:
		return
	theme_stamp = stamp
	for state in ["normal", "disabled", "hover", "pressed"]:
		var box := ThemeStyle.box(
			presentation_settings.card_base_color,
			family_tint,
			selected or state == "pressed",
			interaction_hovered or state == "hover",
			affordable,
			storm_active,
			storm_color,
			card_data.tier if card_data != null else 1
		)
		ThemeStyle.shade_affordability(box, presentation_settings.card_base_color, family_tint, _affordability_ink,
			selected or interaction_hovered or state in ["hover", "pressed"])
		if angular_face:
			box.cut = 15.0
			box.top_slant = 7.0
			box.bg_color = Color(box.bg_color.lerp(family_tint.darkened(0.7), 0.19), 0.94)
			box.depth_color = Holo.DEFAULT.surface_depth.darkened(0.30)
			box.lower_edge = family_tint.darkened(0.18)
			if recovery_face: box.border_width_top = maxf(2.4, box.border_width_top)
		if aerospace_face:
			box.cut = 19.0
			box.top_slant = 0.0 if _compact_finish else 12.0
			_ink_aerospace(box)
		elif card_data != null and card_data.effects.has("trap"):
			box.lower_edge = DeckBack.TRAP_INK
			box.lower_surface = DeckBack.TRAP_DEPTH
		add_theme_stylebox_override(state, box)
	# Keep native keyboard focus visible without a second, unrelated blue border.
	var focus := Holo.frame("focus", family_tint)
	focus.cut = 8.0
	focus.set_content_margin_all(0)
	add_theme_stylebox_override("focus", focus)
	queue_redraw()


func _ink_aerospace(box: Holo.Frame) -> void:
	if _compact_finish:
		var face_ink := DeckBack.TRAP_INK if recovery_face and armed else family_tint
		var vivid := Color.from_hsv(face_ink.h, maxf(0.72, face_ink.s), face_ink.v)
		# Recovery is available regardless of the resources needed to play.
		var strength := 1.0 if recovery_face else _affordability_ink
		var energy := lerpf(0.20, 1.0, strength)
		box.bg_color = Color(Color("#06101a").lerp(vivid, (0.19 + 0.12 * aerospace_depth) * energy), 1.0)
		box.bg_color = box.bg_color.darkened(0.42 * (1.0 - strength))
		box.depth_color = Color("#02060d")
		box.lower_surface = Color("#02060d").lerp(vivid, 0.055 * energy)
		box.border_color = Color(vivid.lerp(Color.WHITE, 0.35), 1.0)
		box.lower_edge = vivid.lerp(Color.WHITE, 0.46 * aerospace_edge)
		box.border_width_top = maxf(box.border_width_top, 2.2)
		if card_data != null and card_data.effects.has("trap"):
			# Retain the canonical resource-family border for unarmed traps.
			if not (recovery_face and armed): box.border_color = Color(family_tint, box.border_color.a)
			box.lower_edge = DeckBack.TRAP_INK
			box.lower_surface = DeckBack.TRAP_DEPTH.darkened(0.5 * (1.0 - strength))
		return
	var saturation := lerpf(0.28, 1.0, _affordability_ink)
	var tint := family_tint * saturation
	box.bg_color = Color(Color("#0c1a29").lerp(tint, 0.28 * aerospace_depth).darkened(0.35 * (1.0 - _affordability_ink)), 0.96)
	box.depth_color = Color("#031019")
	box.lower_surface = Color("#020b12").lerp(tint, 0.075 * aerospace_depth)
	box.lower_edge = family_tint.lerp(Color.WHITE, 0.22 * aerospace_edge)
	box.border_color.a *= lerpf(0.64, 1.0, aerospace_edge)
	if card_data != null and card_data.effects.has("trap"):
		box.lower_edge = DeckBack.TRAP_INK
		box.lower_surface = DeckBack.TRAP_DEPTH.darkened(0.5 * (1.0 - _affordability_ink))


func set_armed(active: bool) -> void:
	if active and trap_back == null:
		trap_back = DeckBack.new()
		trap_back.name = "ArmedTrap"
		trap_back.stack = false
		trap_back.trap = true
		trap_back.assembly = 1.0
		var backing := ColorRect.new()
		backing.color = DeckBack.TRAP_DEPTH
		backing.color.a = 1.0
		backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
		trap_back.add_child(backing)
		backing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		backing.show_behind_parent = true
		add_child(trap_back)
		var caption := Label.new()
		caption.text = "ARMED TRAP"
		caption.add_theme_color_override("font_color", DeckBack.TRAP_INK.lightened(0.55))
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		trap_back.add_child(caption)
		caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		caption.offset_top = 18
		caption.offset_left = -78
		caption.offset_right = 78
		# Trap backs are created after the resting face; inherit its hand projection too.
		if _projected_material != null: _inherit_projection(self)
	if active:
		trap_back.position = Vector2.ZERO
		trap_back.size = Vector2(size.x, size.y if streamlined_face and not recovery_face else $DiscardButton.position.y)
		trap_back.pivot_offset = trap_back.size * 0.5
		$DiscardButton.text = "Disarm Trap"
		$DiscardButton.tooltip_text = "End turn. Draw a replacement. No refund."
		$DiscardButton.add_theme_color_override("font_color", DeckBack.TRAP_INK)
		$DiscardButton.add_theme_color_override("font_disabled_color", DeckBack.TRAP_INK.darkened(0.22))
	if armed == active:
		if active and is_instance_valid(trap_back):
			trap_back.visible = not (_compact_finish and recovery_face)
		_sync_compact_recovery()
		return
	armed = active
	trap_back.visible = active and not (_compact_finish and recovery_face)
	if not active:
		refresh_card()
	elif _compact_finish and recovery_face:
		_sync_compact_recovery()
	elif HoloMotion.duration(0.16) > 0:
		trap_back.scale.x = 0.05
		HoloMotion.start(trap_back, &"flip").tween_property(trap_back, "scale:x", 1.0, 0.16)


func set_discardable(allowed: bool) -> void:
	$DiscardButton.disabled = not allowed


## Spend available face space on legibility, preserving any comparison footer.
func fit_focus_description(minimum_font: int) -> void:
	var label: Label = $DescriptionLabel
	label.offset_bottom = size.y - 12 - _collection_footer
	var available := label.offset_bottom - label.offset_top
	var original: int = presentation_settings.compact_description_font_size
	for font_size in range(maxi(original, minimum_font), original - 1, -1):
		label.add_theme_font_size_override("font_size", font_size)
		var copy := Summary.fit(card_data, label, available)
		if font_size == original or Summary._height(copy.text, label) <= available:
			label.text = copy.text
			return


func set_ion_glow(active: bool, tint: Color = Color(0.15, 0.55, 1.0)) -> void:
	# Preserve the existing storm cue; active selection keeps its family-colored glow.
	if storm_active == active and storm_color == tint: return
	storm_active = active
	storm_color = tint
	apply_card_theme()


func _play_rarity_sweep() -> void:
	if Engine.is_editor_hint() or not is_inside_tree() or not is_visible_in_tree(): return
	var seconds := HoloMotion.duration(Holo.DEFAULT.meter_seconds, true)
	if seconds <= 0.0: return
	_sweep = 0.001
	HoloMotion.start(self, &"rarity").tween_property(self, "_sweep", 1.0, seconds)


func _draw() -> void:
	if _sweep > 0.0 and _sweep < 1.0 and card_data != null and card_data.tier == 3:
		var point := lerpf(14, 143, _sweep)
		draw_line(Vector2(point, 4), Vector2(point + 34, 4),
			Color(TIER_THREE_INK, sin(_sweep * PI) * (0.8 if affordable else 0.42)), 2.0, true)
	if _compact_finish:
		if recovery_face and card_data != null:
			var recovery_ink := DeckBack.TRAP_INK if armed else family_tint
			draw_line(Vector2(15, 73), Vector2(183, 73), Color(recovery_ink, 0.48), 1.0)
			draw_line(Vector2(15, 238), Vector2(183, 238), Color(recovery_ink, 0.48), 1.0)
		return
	# Slim visible footer; the existing full-width Button retains its larger hitbox.
	draw_rect(Rect2(7, 294 - footer_visual_height, 184, footer_visual_height - 3), Color("0b121c"))
	draw_line(
		Vector2(12, 294 - footer_visual_height),
		Vector2(186, 294 - footer_visual_height),
		Color(DeckBack.TRAP_INK if card_data != null and card_data.effects.has("trap") else family_tint, 0.25),
		1.0
	)
