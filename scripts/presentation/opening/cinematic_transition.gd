extends RefCounted
## Small, scene-owned building blocks for camera, UI and fully covered handoffs.
const NIGHT := Color("07101b")
const SKY := Color("afcde0")


static func shot(camera: Camera3D, at: Vector3, target: Vector3) -> Transform3D:
	return Transform3D(camera.basis, at).looking_at(target, Vector3.UP)


static func move_camera(timeline: Tween, camera: Camera3D, target: Transform3D, seconds: float) -> PropertyTweener:
	return timeline.tween_property(camera, "transform", target, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


static func tint(timeline: Tween, cover: ColorRect, color: Color, seconds: float) -> PropertyTweener:
	return timeline.tween_property(cover, "color", color, seconds).set_trans(Tween.TRANS_SINE)


static func release_scene(destination: Node, color: Color, seconds: float, was_paused: bool, prepare_frame := Callable()) -> void:
	var tree := destination.get_tree()
	var cover := CanvasLayer.new()
	cover.layer = 300
	cover.process_mode = Node.PROCESS_MODE_ALWAYS
	destination.add_child(cover)
	var plate := ColorRect.new()
	plate.color = color
	plate.mouse_filter = Control.MOUSE_FILTER_STOP
	plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.add_child(plate)
	var restore: Callable = func(): tree.paused = was_paused
	destination.tree_exiting.connect(restore, CONNECT_ONE_SHOT)
	# Scene ownership can change inside a process-frame callback. Start the
	# reveal after the newly owned scene has had a frame boundary; a single
	# long render frame must not consume the whole fade before observers can
	# see the covered, paused destination. The exit guard is already armed.
	await tree.process_frame
	if not is_instance_valid(destination) or not destination.is_inside_tree() or destination.is_queued_for_deletion(): return
	var reveal := destination.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tint(reveal, plate, Color(color, 0), seconds)
	# During the color fade, the camera may already be moving while the
	# destination simulation is still paused. Keep the projections in sync.
	if prepare_frame.is_valid():
		reveal.parallel().tween_method(func(_progress: float): prepare_frame.call(), 0.0, 1.0, seconds)
	reveal.tween_callback(func():
		destination.tree_exiting.disconnect(restore)
		restore.call()
		cover.queue_free())
