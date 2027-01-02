extends RefCounted
# Encounter completion and persistent values, independent of Board/hand lifetimes.
const TACTICAL_RESOURCES: int = 5
const STRATEGIC_SHIELDS: int = 10
const RESOURCE_BONUS_NAME := "Hull Recovery Bonus"
const SHIELD_BONUS_NAME := "Production Advantage Bonus"
var result_id: int = get_instance_id()
var encounter_index: int = -1
var system_number: int = 0
var winner: String = ""
var result_cause: String = ""
var escaped_by_ftl: bool = false
var player_hull: int = 0
var salvage: int = 0
var salvage_rewards: Dictionary = {}
var skill_points: int = 0
var skill_overflow: bool = false
var battles_won: int = 0
var earned_tactical: bool = false
var earned_strategic: bool = false
var allied_support: bool = false
var enemy_hull_fraction := 1.0
var strategic_summary := ""
var tactical_resources: int = TACTICAL_RESOURCES
var strategic_shields: int = STRATEGIC_SHIELDS

# Presentation-only receipt of actual amounts granted for the next battle.
var awarded_resource_bonus: int = 0
var awarded_shield_bonus: int = 0
