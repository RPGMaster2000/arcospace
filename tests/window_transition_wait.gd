extends RefCounted
## Wait for actual modal teardown rather than assuming a frame count or timer.
## A missed click or stuck transition still fails the caller's visibility assertion.
## Wall-clock bound prevents a broken animation from hanging CI.
static func until_closed(target: Control) -> void:
	var deadline := Time.get_ticks_msec() + 5000
	while is_instance_valid(target) and target.visible and Time.get_ticks_msec() < deadline:
		await target.get_tree().process_frame

# Loading covers make actual scene handoffs asynchronous on rendered runners.
# Wait for the intended destination AND the input barrier to leave; timing
# does not substitute for the existing state assertions at each call site.
static func scene_ready(tree: SceneTree, suffix: String) -> bool:
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		var scene := tree.current_scene
		if is_instance_valid(scene) and scene.scene_file_path.ends_with(suffix) and not scene.has_node("SceneLoadingCover"):
			return true
		await tree.process_frame
	return false

static func battle_ready(tree: SceneTree, host: Control) -> bool:
	var deadline := Time.get_ticks_msec() + 20000
	while is_instance_valid(host) and Time.get_ticks_msec() < deadline:
		if is_instance_valid(host.battle) and not host.has_node("SceneLoadingCover"):
			return true
		await tree.process_frame
	return false
