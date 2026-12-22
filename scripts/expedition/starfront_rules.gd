extends Resource
## Strategic seconds and fractions of player speed / maximum integrity.
@export_group("Occupation and deployments")
@export_range(0.0, 1.0, 0.01) var two_planets_chance := 0.75
@export_range(1, 5) var initial_fighters := 4
@export var first_missile := Vector2(8, 12)
@export var missile_interval := Vector2(15, 20)
@export var first_fighter := Vector2(20, 30)
@export var fighter_interval := Vector2(35, 45)
@export_range(1, 4) var fighters_per_planet := 2
@export_range(0.01, 2.0, 0.01) var missile_speed := 0.30
@export_range(0.01, 2.0, 0.01) var fighter_speed := 0.20
@export_range(0.01, 2.0, 0.01) var mothership_speed := 0.10
@export_range(1, 100) var advancement_defeats := 6
@export_range(0.0, 1.0, 0.01) var superiority_damage := 0.30
## Only new modern public opening sectors; applied to the committed enemy development record.
@export var opening_mothership_limits: Dictionary = {}
@export_group("Homeworld damage")
@export_range(0.0, 1.0, 0.01) var missile_damage := 0.05
@export_range(0.0, 1.0, 0.01) var fighter_damage := 0.08
@export_range(0.0, 1.0, 0.01) var mothership_damage := 0.15
@export_range(0.1, 120.0, 0.1) var mothership_attack_interval := 5.0
@export_group("Liberation rewards")
@export var liberation_salvage_multiplier := 3
@export var liberation_skill_points := 1
## Hull repair, free upgrade, bonus salvage, free card selection.
@export var bonus_weights := Vector4(30, 30, 20, 20)
@export_range(0.0, 1.0, 0.01) var restoration_fraction := 0.25
@export var additional_salvage_multiplier := 1
@export_group("Retries and strategic encounter costs")
@export_range(0.0, 1.0, 0.01) var defeat_hull_fraction := 0.15
@export var retries_enabled := true
@export var retry_seconds := 10.0
@export var battle_seconds := 3.0
@export var assault_seconds := 5.0
@export var interception_seconds := 1.0
