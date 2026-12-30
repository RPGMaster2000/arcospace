extends RefCounted
## Applies only visual state to explicit scene inputs. The host owns its lighting rig.
const Profile = preload("res://scripts/presentation/environments/environment_profile.gd")
const Backdrop = preload("res://scripts/presentation/surfaces/backdrop_binding.gd")

var profile: Profile
var amount := 0.0
var _root: Node3D
var _backdrop: Backdrop
var _scenery: Node3D
var _original := {}
var _transition: Tween
var _compact := false


func _init(root_node: Node3D, backdrop_binding: Backdrop) -> void:
	_root = root_node
	_backdrop = backdrop_binding


func apply(next: Profile, compact: bool, cosmetic_seed: int = 1701, include_scenery := true) -> void:
	_cancel_transition()
	if is_instance_valid(_scenery): _scenery.free()
	_scenery = null
	for node in _original:
		if not is_instance_valid(node): continue
		var state: Dictionary = _original[node]
		node.transform = state.transform
		node.visible = state.visible
		node.process_mode = state.process_mode
		if node is GeometryInstance3D: node.material_override = state.material
	_original.clear()
	profile = next
	_compact = compact
	amount = 0.0
	_backdrop.apply(profile.backdrop if profile != null else null, compact)
	if profile == null: return
	for path in profile.poses:
		var node := _remember(path)
		if node != null: node.transform = profile.poses[path]
	for path in profile.materials:
		var node := _remember(path) as GeometryInstance3D
		if node != null: node.material_override = profile.materials[path]
	for path in profile.hidden:
		var node := _remember(path)
		if node != null:
			node.hide()
			node.process_mode = Node.PROCESS_MODE_DISABLED
	if include_scenery and profile.scenery != null:
		var mount := _root.get_node_or_null(profile.scenery_mount) as Node3D
		if mount == _root or (mount != null and _root.is_ancestor_of(mount)):
			_scenery = profile.scenery.instantiate() as Node3D
			if _scenery.has_method("set_cosmetic_seed"): _scenery.set_cosmetic_seed(cosmetic_seed)
			if _scenery.has_method("set_world_quality"): _scenery.set_world_quality(compact)
			mount.add_child(_scenery)


func set_compact(compact: bool) -> void:
	if _compact == compact: return
	_compact = compact
	_backdrop.set_compact(compact)
	if is_instance_valid(_scenery) and _scenery.has_method("set_world_quality"):
		_scenery.set_world_quality(compact)


func _remember(path: NodePath) -> Node3D:
	if path.is_empty() or path.is_absolute(): return null
	var node := _root.get_node_or_null(path) as Node3D
	if node == null or not _root.is_ancestor_of(node): return null
	if not _original.has(node):
		_original[node] = {"transform": node.transform, "visible": node.visible,
			"process_mode": node.process_mode, "material": node.material_override if node is GeometryInstance3D else null}
	return node


func planet() -> Node3D:
	return _root.get_node_or_null(profile.planet) as Node3D if profile != null and not profile.planet.is_empty() else null


func set_treatment(value: float) -> void:
	_cancel_transition()
	_update_treatment(value)


func transition(host: Node, scenic: bool, animated: bool) -> void:
	if profile == null: return
	var target := 1.0 if scenic else 0.0
	_cancel_transition()
	if not animated or not host.is_inside_tree() or is_equal_approx(amount, target):
		_update_treatment(target)
		return
	_transition = host.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_transition.tween_method(_update_treatment, amount, target, 0.32)


func _cancel_transition() -> void:
	if _transition != null and _transition.is_valid(): _transition.kill()
	_transition = null


func _update_treatment(value: float) -> void:
	amount = clampf(value, 0.0, 1.0)
	_backdrop.set_treatment(amount)
