extends SceneTree

const Arrival = preload("res://scripts/presentation/star_system/derelict_arrival.gd")
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func run() -> void:
	var image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	var texture := ImageTexture.create_from_image(image)
	var arrival := Arrival.new()
	root.add_child(arrival)
	arrival.present(texture, true, true, Vector2(0.5, 0.5))
	arrival.set_process(false)
	arrival._progress = 1.0
	arrival._render_interval = 0.1
	var initial: Vector3 = arrival._debris[0].position
	arrival._process(0.01)
	check(arrival._debris[0].position == initial, "Debris waits for the bounded update cadence")
	arrival._process(0.2)
	check(arrival._debris[0].position != initial, "Debris drifts when an update is due")
	check(arrival.wreck_view.render_target_update_mode == SubViewport.UPDATE_ONCE, "Drift requests one render, not continuous rendering")
	arrival._motion_changed(0)
	check(not arrival.is_processing() and not arrival.animate, "Switching to Reduced Motion stops idle effects immediately")
	var viewport_id := arrival.wreck_view.get_instance_id()
	arrival.dismiss(false)
	await process_frame
	await process_frame
	check(not is_instance_id_valid(viewport_id), "Closing releases the wreck viewport")
	arrival = Arrival.new()
	root.add_child(arrival)
	arrival.present(texture, false, false, Vector2(0.5, 0.5))
	check(not arrival.is_processing(), "Reduced motion does not animate the wreck")
	arrival.queue_free()
	await process_frame
	print("Derelict idle: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
