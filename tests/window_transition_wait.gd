extends RefCounted
## Wait for actual modal teardown rather than assuming a frame count or timer.
## A missed click or stuck transition still fails the caller's visibility assertion.
## Wall-clock bound prevents a broken animation from hanging CI.
static func until_closed(target: Control) -> void:
	var deadline := Time.get_ticks_msec() + 5000
	while is_instance_valid(target) and target.visible and Time.get_ticks_msec() < deadline:
		await target.get_tree().process_frame
