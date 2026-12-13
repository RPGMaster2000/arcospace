extends SceneTree

const Ship = preload("res://scripts/ships/ship_3d.gd")
const Propulsion = preload("res://scripts/presentation/spacecraft_propulsion.gd")
const Nozzle = preload("res://scripts/presentation/propulsion_nozzle.gd")
const Weapon = preload("res://scripts/effects/imported_combat_vfx.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if condition: return
	failures += 1
	push_error(message)


func run() -> void:
	for fixture in [["endeavour", 2], ["ganymede", 5], ["rustjack", 2], ["sentinel_dreadnought", 3]]:
		var scene := load("res://scenes/ships/%s.tscn" % fixture[0]) as PackedScene
		var ship := scene.instantiate() as Ship
		var other := scene.instantiate() as Ship
		root.add_child(ship)
		root.add_child(other)
		ship.set_process(false)
		other.set_process(false)
		var engine := ship.propulsion
		check(engine.nozzles.size() == fixture[1], fixture[0] + " operating nozzle count")
		check(not ship.shield.visible and ship.shield_strength > 0, "Live idle shield is hidden")
		var rest := ship.measure_hull()
		var shield_pose := ship.shield.transform
		ship.set_propulsion(Propulsion.Mode.FTL_DEPART, 1.0, 0.0, true)
		for i in engine.nozzles.size():
			var nozzle := engine.nozzles[i]
			var aperture := nozzle.mount.to_global(nozzle.point) if nozzle.anchor == null else nozzle.anchor.global_position
			var axis := -nozzle.mount.global_basis.x if nozzle.anchor == null else -nozzle.anchor.global_basis.z
			check(nozzle.jet.global_position.is_equal_approx(aperture) and nozzle.jet.visible, "Exhaust starts on the engine aperture")
			check(nozzle.jet.global_basis.y.normalized().dot(axis.normalized()) > 0.99,
				"Exhaust extends aft along the nozzle axis")
			check(nozzle.jet.mesh == other.propulsion.nozzles[i].jet.mesh and
				nozzle.plume != other.propulsion.nozzles[i].plume, "Reusable geometry and per-instance uniforms")
			check(nozzle.jet.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Shadow-free exhaust")
		check(ship.measure_hull().is_equal_approx(rest) and ship.shield.transform == shield_pose,
			"Exhaust has no influence on camera bounds or shield geometry")
		var jet := engine.nozzles[0].jet
		var origin := jet.global_position
		ship.body.position += Vector3(3.0, 1.0, 0.0)
		check(jet.global_position.is_equal_approx(origin + ship.global_basis * Vector3(3.0, 1.0, 0.0)),
			"Exhaust follows the cinematic Body mount")
		ship.free()
		other.free()

	var ship := preload("res://scenes/ships/rustjack.tscn").instantiate() as Ship
	# Recreate a mixed authored and discovered fixture now that Rustjack mounts both nozzles.
	for child in ship.get_node("Body").get_children():
		if child is Nozzle: child.free()
	var marker := Nozzle.new()
	marker.position = Vector3(-1.75, 0.17, 0.42)
	marker.rotate_y(PI / 2.0)
	marker.engine_mesh = ship.get_node("Body/Engine")
	ship.get_node("Body").add_child(marker)
	root.add_child(ship)
	ship.set_process(false)
	var engine := ship.propulsion
	check(engine.nozzles.size() == 2 and engine.nozzles[0].anchor == marker, "Explicit anchor replaces auto discovery")
	check(engine.nozzles[0].jet.global_position.is_equal_approx(marker.global_position),
		"Explicit nozzle uses the authored position")
	marker.active = false
	ship.set_propulsion(Propulsion.Mode.ACCELERATE, 0.94, 1.0)
	engine.update_presentation(0.06, 1.0, false)
	check(engine.thrust > 0.14 and engine.thrust < 0.94 and not engine.nozzles[0].jet.visible and
		engine.nozzles[1].jet.visible, "Continuous response and independent activation")
	engine.update_presentation(1.0, 1.0, false)
	await create_timer(0.1).timeout
	check(is_instance_valid(engine.audio) and engine.audio.playing, "Thrust engages one dedicated voice")
	var player := engine.audio
	var stream := player.stream as AudioStreamWAV
	check(stream.format == AudioStreamWAV.FORMAT_16_BITS and stream.loop_mode == AudioStreamWAV.LOOP_FORWARD
		and stream.loop_begin == 0 and stream.loop_end == 48000,
		"The engine loops across both seconds of the lossless source")
	ship.set_propulsion(Propulsion.Mode.SUSTAINED, 0.46, 1.0, true)
	await create_timer(0.05).timeout
	check(engine.audio == player and player.stream == stream and player.playing, "Sustained thrust reuses the voice")
	var sfx := root.get_node("Sfx")
	var saved_volume: float = sfx.volume
	sfx.set_volume(0.0, false)
	await process_frame
	await process_frame
	check(not player.playing, "Mute stops engine playback")
	sfx.set_volume(saved_volume, false)
	ship.set_propulsion(Propulsion.Mode.DECELERATE, 0.1, 0.0, true)
	await create_timer(0.3).timeout
	check(not player.playing and player.level == 0.0, "Deceleration fades to silence")

	var target := Weapon.beam_origin(ship)
	var source := ship.shield.to_global(Vector3(4.0, 0.35, 0.18))
	var point := Weapon.weapon_endpoint(source, ship)
	var shell := ship.shield.get_aabb()
	var normalized := (ship.shield.to_local(point) - shell.get_center()) / (shell.size * 0.5)
	check(absf(normalized.length() - 1.0) < 0.001 and point.distance_to(target) > 0.5,
		"Hidden shield still intercepts the weapon at its fitted surface")
	check(Weapon.weapon_endpoint(source, ship, false) == target, "Piercing cue can reach the hull")
	var first := create_tween()
	first.pause()
	ship.flash_shield(first, point, point - source, 3, 0.24)
	var second := create_tween()
	second.pause()
	ship.flash_shield(second, ship.shield.to_global(Vector3.LEFT), Vector3.RIGHT, 18, 0.24)
	ship.set_shield_strength(8)
	var patches := ship.shield_contacts.patches
	check(not ship.shield.visible and patches[0].visible and patches[1].visible, "Shield refresh preserves overlapping local flashes")
	var third := create_tween()
	third.pause()
	ship.flash_shield(third, point, point - source, 4)
	first.custom_step(0.25)
	check(patches[0].visible, "An older callback cannot clear its reused patch")
	ship.clear_shield_effects()
	check(not ship.shield.visible and not patches[0].visible and not patches[1].visible,
		"Cancellation hides every reactive surface")
	second.kill()
	third.kill()
	var restore := create_tween()
	restore.pause()
	ship.animate_shield(restore, 0.3, true)
	check(ship.shield.visible, "Restoration reveals an energy sweep")
	restore.custom_step(0.4)
	check(not ship.shield.visible and ship.shield_strength == 8, "Restoration leaves an active invisible shield")
	var destruction := create_tween()
	destruction.pause()
	ship.animate_destruction(destruction, false)
	check(not engine.nozzles[1].jet.visible and not player.playing and not ship.shield.visible,
		"Destruction immediately stops exhaust, audio and shields")
	destruction.custom_step(4.0)
	await process_frame
	ship.free()
	await process_frame
	check(not is_instance_valid(player), "The engine voice shares ship lifetime")
	print("Spacecraft propulsion: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
