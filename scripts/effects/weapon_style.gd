extends Resource
## Authoring inputs for one discharge and its resolved responses.

@export var title := ""
@export var family: StringName = &"beam"
@export_enum("pulse", "beam", "phase", "orb", "guided", "rail", "arc", "pod", "breach", "local", "transfer", "field") var delivery := "pulse"
@export var tint := Color("76cdff")
@export var secondary := Color("e4faff")
@export_range(0.01, 0.18, 0.005) var width := 0.045
@export_range(1, 5) var count := 1
@export_range(1, 3) var compact_count := 1
@export_range(0.0, 0.22, 0.01) var stagger := 0.09
@export_range(0.05, 2.0, 0.05) var trail_length := 0.46
@export_range(0.0, 0.6, 0.01) var arc_height := 0.0
@export_range(0.45, 2.0, 0.05) var thrust_curve := 1.0
@export_range(0.02, 0.15, 0.005) var charge_seconds := 0.085
@export_range(0, 6) var branches := 0
@export_enum("plain", "plasma", "exotic", "ion", "metal") var core := "plain"
@export_enum("pin", "cone", "ring", "none") var muzzle := "pin"
@export_enum("flash", "plasma", "shock", "blast", "torpedo", "arc", "exotic", "breach", "embers", "shatter") var impact := "flash"
@export var sound: StringName = &"weapon_discharge"
@export var source := ""
@export var cue: StringName
@export var faction_tints: Dictionary[String, Color] = {}
## Gather the cosmetic charge from the fitted shield surface before firing.
@export var shield_fed := false
