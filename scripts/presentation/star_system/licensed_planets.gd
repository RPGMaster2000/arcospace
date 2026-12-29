extends RefCounted
## Owner-installed textures only. A complete public build has no private paths.
const ROOT := "res://private/planets/playswap/"
const SURFACE := preload("res://shaders/licensed_planet_surface.gdshader")
const CLOUDS := preload("res://shaders/licensed_planet_clouds.gdshader")
const RINGS := preload("res://shaders/licensed_planet_rings.gdshader")

# Twenty-nine compatible exterior textures. Hollow/shattered worlds require
# distinct geometry and remain excluded from a surface-only replacement.
const FAMILIES := {
	"terrestrial": ["terra","archipelago","autumn","city","colony","coral","deep-ocean","jungle","swamp","fungal","eyeball"],
	"rocky": ["canyon","crystal","mercury","red"],
	"barren": ["irradiated","salt","red","mercury"],
	"desert": ["desert","canyon","red","salt"],
	"frozen": ["ice","eyeball"],
	"volcanic": ["ash","lava","irradiated"],
	"gas_giant": ["gas-amber","gas-azure","gas-mint","gas-violet","ringed-gold","ringed-ice","storm","toxic"]
}
const HABITABLE := ["terra","archipelago","autumn","city","colony","coral","deep-ocean","jungle"]
const ALIEN := ["fungal","eyeball","swamp","coral"]
const AIR_TINTS := {
	"gas-amber": Color("eab879"), "gas-azure": Color("88c9f5"),
	"gas-mint": Color("9cd2b4"), "gas-violet": Color("b8a6e3"),
	"ringed-gold": Color("e1c889"), "storm": Color("a6a7cd"),
	"fungal": Color("b4a1dd"), "swamp": Color("9ebd9b"),
	"toxic": Color("bbd097"), "ash": Color("c48879"),
	"irradiated": Color("a3c4a0")
}

static func all_skins() -> Array[String]:
	var result: Array[String] = []
	for choices in FAMILIES.values():
		for skin in choices:
			if not result.has(skin): result.append(skin)
	return result

static func available() -> Array[String]:
	var result: Array[String] = []
	for skin in all_skins():
		if ResourceLoader.exists(ROOT + "map/" + skin + "-colour.jpg"): result.append(skin)
	return result

static func eligible(data: Dictionary) -> Array:
	var kind: String = data.get("type", "")
	if kind == "terrestrial":
		if str(data.get("name", "")).to_upper() == "HOMEWORLD": return HABITABLE
		if data.get("alien", false): return ALIEN
		return HABITABLE + ["swamp"]
	return FAMILIES.get(kind, [])

static func choose(data: Dictionary, installed: Array, used: Array) -> String:
	var candidates: Array = eligible(data).filter(func(skin): return installed.has(skin))
	if candidates.is_empty(): return ""
	var fresh := candidates.filter(func(skin): return not used.has(skin))
	if not fresh.is_empty(): candidates = fresh
	var slot := posmod(hash("%s:licensed-planet-v1" % data.get("material_seed", 0)), candidates.size())
	return candidates[slot]

static func assign(planets: Array, installed: Array) -> Dictionary:
	var result := {}
	var used := []
	for planet in planets:
		var skin := choose(planet, installed, used)
		if skin.is_empty(): continue
		result[planet.index] = skin
		used.append(skin)
	return result

static func valid_skin(kind: String, skin: String) -> bool:
	return FAMILIES.get(kind, []).has(skin)

static func texture(skin: String, channel: String, detail: bool) -> Texture2D:
	var suffix := ".webp" if channel == "clouds" else ".jpg"
	var name := skin + "-" + channel + suffix
	var path := ROOT + ("detail/" if detail else "map/") + name
	if detail and not ResourceLoader.exists(path):
		path = ROOT + "map/" + name
	if not ResourceLoader.exists(path): return null
	return load(path) as Texture2D

static func surface(kind: String, skin: String, detail: bool) -> ShaderMaterial:
	if not valid_skin(kind, skin): return null
	var color := texture(skin, "colour", detail)
	if color == null: return null
	var material := ShaderMaterial.new()
	material.shader = SURFACE
	material.set_shader_parameter("surface_color", color)
	material.set_shader_parameter("detail", detail)
	material.set_shader_parameter("gas", kind == "gas_giant")
	var air: Color = AIR_TINTS.get(skin, Color("69a9e8"))
	material.set_shader_parameter("atmosphere_tint", air)
	for channel in (["normal","orm","emission"] if detail else ["emission"]):
		var image := texture(skin, channel, detail)
		if image == null: continue
		material.set_shader_parameter("surface_" + channel, image)
		material.set_shader_parameter("has_" + channel, true)
	return material

static func clouds(skin: String, detail: bool) -> ShaderMaterial:
	var image := texture(skin, "clouds", detail)
	if image == null: return null
	var material := ShaderMaterial.new()
	material.shader = CLOUDS
	material.set_shader_parameter("cloud_image", image)
	material.set_shader_parameter("detail", detail)
	return material

static func rings(skin: String, mesh: TorusMesh, stellar: Vector3) -> ShaderMaterial:
	var ring_skin := "ringed-gold" if skin in ["ringed-gold","gas-amber","toxic"] else "ringed-ice"
	var path := ROOT + "detail/" + ring_skin + "-ring.png"
	if not ResourceLoader.exists(path): return null
	var image := load(path) as Texture2D
	if image == null: return null
	var material := ShaderMaterial.new()
	material.shader = RINGS
	material.set_shader_parameter("ring_image", image)
	material.set_shader_parameter("inner_radius", mesh.inner_radius)
	material.set_shader_parameter("outer_radius", mesh.outer_radius)
	material.set_shader_parameter("stellar_position", stellar)
	return material
