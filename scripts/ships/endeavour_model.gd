extends "res://scripts/ships/enemy_ship_model.gd"

# Keep the imported mesh resources local to each imported player ship instance. The shared
# controller still owns hull tint, shields, damage, repair and engine effects.
func _ready() -> void:
	for part in $Body.find_children("*", "MeshInstance3D", true, false):
		if part.mesh != null and not part is MechanicalDetail:
			part.mesh = part.mesh.duplicate() as Mesh
	super._ready()
