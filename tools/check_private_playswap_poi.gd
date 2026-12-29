extends SceneTree
## Optional local acceptance check; does not require the paid pack in public CI.
const Catalogue = preload("res://scripts/presentation/star_system/poi_catalog.gd")
const Models = preload("res://scripts/presentation/star_system/destination_models.gd")
const Miniature = preload("res://scripts/presentation/star_system/poi_miniature.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func triangle_count(model: Node3D) -> int:
	var total := 0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null: continue
		for surface in node.mesh.get_surface_count():
			var arrays: Array = node.mesh.surface_get_arrays(surface)
			var indices: Variant = arrays[Mesh.ARRAY_INDEX]
			var vertices: Variant = arrays[Mesh.ARRAY_VERTEX]
			total += int((indices.size() if indices != null and not indices.is_empty() else vertices.size()) / 3)
	return total

func run() -> void:
	var entries := Catalogue.read_config(Catalogue.GENERATED_CONFIG)
	check(entries.size() == 12, "All twelve existing site replacement configurations loaded")
	# Test generated art independently of any owner-authored extra config.
	Catalogue._private_entries = entries
	var rng := RandomNumberGenerator.new()
	Preferences.set_ui_motion(0)
	for kind in entries:
		if kind != "gas_giant":
			var chart := Models.build({"model_kind":kind, "starfront_chart":true}, rng)
			var n := triangle_count(chart)
			check(chart.name == "PoIReplacement" and n > 10 and n <= 3000, "%s map triangles %d" % [kind,n])
			for mesh in chart.find_children("*", "MeshInstance3D", true, false):
				check(mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, kind + " map has no shadow caster")
			chart.free()
		else:
			var gas := Models.build({"model_kind":kind, "starfront_chart":true}, rng)
			check(gas.has_meta("radius") and gas.name != "PoIReplacement", "Gas giant remains an astronomical body")
			gas.free()
		var miniature := Miniature.new()
		root.add_child(miniature)
		miniature.present(kind, 1234)
		var count := triangle_count(miniature.model)
		check(miniature.model.name == "PoIReplacement" and count > 10 and count <= 18000, "%s dossier triangles %d" % [kind,count])
		check(miniature.model.find_children("*", "CollisionObject3D", true, false).is_empty(), kind + " presentation has no collisions")
		check(not miniature.is_processing(), kind + " respects reduced motion")
		miniature.free()
		print(kind, ": ", count, " detail triangles")
	var port := preload("res://scripts/presentation/star_system/outpost_arrival.gd").new()
	root.add_child(port)
	port.present(null, Vector2.ZERO, false, false)
	check(is_instance_valid(port._replacement) and is_instance_valid(port._guide), "Trading outpost uses complete licensed station with guide")
	port.free()
	var wreck := preload("res://scripts/presentation/star_system/derelict_arrival.gd").new()
	root.add_child(wreck)
	wreck.present(null, false, false, Vector2.ZERO)
	check(is_instance_valid(wreck._replacement), "Derelict arrival uses licensed wreck")
	wreck.free()
	Catalogue._private_entries = null
	print("Private Playswap PoI: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
