extends Resource
## Materials and silhouette are independent of encounters and navigation.

enum Form { TRADE, RESEARCH, EXTRACTION, DEFENSE, ORBITAL_RING }

@export var form := Form.RESEARCH
@export var armour := Color("394b59")
@export var inset := Color("18252f")
@export var alloy := Color("7a8790")
@export var navigation := Color("80d5f7")
@export_range(0.7, 3.0, 0.05) var ring_radius := 1.36
@export_range(0.4, 2.0, 0.05) var spine_length := 1.15
