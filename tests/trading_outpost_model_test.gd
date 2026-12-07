extends SceneTree
# Test the production factory with or without the separately transferred pilot assets.
const Models = preload("res://scripts/presentation/star_system/destination_models.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 734
	var expected := RandomNumberGenerator.new()
	expected.seed = 734
	expected.randf()
	var station := Models.build({"model_kind": "trading_outpost"}, rng)
	check(rng.state == expected.state, "Trading Outpost preserves cosmetic RNG draw")
	if ResourceLoader.exists(Models.TRADING_OUTPOST_PILOT):
		check(station.name == &"ViktorTradingOutpost", "Trading Outpost selects the authored scene")
		for path in ["Base", "Ring"]:
			var part := station.get_node_or_null(path) as MeshInstance3D
			check(part != null, "Station includes " + path)
			if part != null:
				check(part.mesh != null and part.mesh.get_surface_count() > 0, "Imported mesh has geometry")
				var material := part.material_override as StandardMaterial3D
				check(material != null and material.albedo_texture != null and material.normal_texture != null and material.emission_texture != null, "Station uses its supplied textures")
	else:
		print("Viktor station pilot asset not installed; validating procedural fallback only")
		check(station.get_child_count() > 0, "Trading Outpost retains primitive fallback")
	station.free()
	var fuel := Models.build({"model_kind": "fuel_depot"}, rng)
	check(fuel.name != &"ViktorTradingOutpost" and fuel.get_child_count() > 0, "Fuel depot remains unchanged")
	fuel.free()
	var custom := Node3D.new()
	custom.name = "ExplicitOverride"
	var packed := PackedScene.new()
	check(packed.pack(custom) == OK, "Override fixture packs")
	custom.free()
	var overridden := Models.build({"model_kind": "trading_outpost"}, rng, packed)
	check(overridden.name == &"ExplicitOverride", "Explicit replacement retains priority")
	overridden.free()
	print("Trading Outpost pilot: %d failures" % failures)
	quit(1 if failures else 0)
