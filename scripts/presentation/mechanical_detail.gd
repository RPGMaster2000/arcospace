extends MeshInstance3D
## Authored detail inside the physical hull envelope. The host chooses the quality tier.
@export var compact_mesh: Mesh
@export var omit_in_compact := false
## Surface decorations have no independent physical wreck fragment.
@export var include_in_breakup := true

var _full_mesh: Mesh
var _authored_visibility: bool
var _compact := false


func _ready() -> void:
	_full_mesh = mesh
	_authored_visibility = visible
	_apply_quality()


func set_compact(compact: bool) -> void:
	_compact = compact
	if is_node_ready(): _apply_quality()


func _apply_quality() -> void:
	mesh = compact_mesh if _compact and compact_mesh != null else _full_mesh
	visible = _authored_visibility and not (_compact and omit_in_compact)
