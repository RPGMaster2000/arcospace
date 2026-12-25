extends RefCounted
## Contextual links use stable keys so the same reference serves menus and battle help.
const BuildProfile = preload("res://scripts/build_profile.gd")
const ProgressionActions = preload("res://scripts/combat/progression_actions.gd")
const Style = preload("res://scripts/ui/encounter_presentation.gd")
const ESSENTIALS = ["start", "map", "system", "assault", "battle", "resources", "defenses", "victory", "rewards", "station", "installation"]
const ADVANCED = ["cards", "hand", "preview", "emp", "failure", "allocation", "overdrive", "effects", "modifiers", "warzone", "icons"]


static func topic_for_lesson(lesson: String) -> String:
	# Strip instance-specific variants (e.g. modifier.2) before resolving help.
	var topics := {
		"poi": "map",
		"time": "map",
		"modifier": "modifiers",
		"trap": "effects",
		"trap_reaction": "effects",
		"enemy_trap": "effects",
		"allocation": "allocation",
		"persistent": "effects",
		"strip": "defenses",
		"pierce": "defenses",
		"seek": "hand",
		"scan": "hand",
		"jam": "hand",
		"replace": "hand",
		"target": "hand",
		"failure": "failure",
		"emp": "emp",
		"effects": "effects",
		"charge": "battle",
		"tier": "cards",
		"acquisition": "rewards",
		"capacity": "rewards",
		"discipline": "rewards",
		"universal": "rewards",
		"station": "station",
		"merchant": "station",
		"arsenal": "station",
		"preparation": "station",
		"pressure": "system",
		"reinforcements": "system",
		"homeworld_damage": "system",
		"mothership": "system",
		"missile": "system",
		"occupied_planet": "assault",
		"orbital_superiority": "system",
		"installation": "installation",
		"decoy": "installation",
		"convoy": "system",
		"hazard": "modifiers",
		"fleet": "start",
		"boon": "overdrive",
		"overdrive": "overdrive",
		"overdrive_release": "overdrive",
		"warzone": "warzone",
		"warzone_ship": "warzone",
		"warzone_allied": "warzone",
		"warzone_hostile": "warzone",
		"warzone_facility": "warzone",
		"lattice": "warzone",
		"supply_cut": "warzone",
		"capture": "warzone",
		"facility_operation": "warzone",
		"war_effort": "warzone",
		"allied_engagement": "warzone",
		"allied_losses": "warzone",
		"hostile_reserve": "warzone",
		"warzone_economy": "warzone",
		"fleet_logistics": "warzone",
		"fleet_preparations": "warzone",
		"warzone_final": "warzone",
	}
	var section: String = topics.get(lesson.get_slice(".", 0), "")
	if section == "overdrive" and not BuildProfile.overdrive_enabled(): return ""
	return section


static func sections(font: Font) -> Dictionary:
	var chapters := {
		"hand": ["Tactical commands", "Seek: favors a category on the next draw.\nReplace: swaps another card without a discard refund.\nScan: reveals a card in the enemy panel temporarily.\nJam: blocks play for one turn; discard still works. Armed traps cannot be targeted."],
		"start": ["Choose a ship", "Your first expedition starts with Endeavour. Secure System 1 to unlock the other five ships. Settings → Skip Tutorials makes the fleet available immediately."],
		"map": ["Move and inspect", "Select a map destination to travel. Hold a marker to inspect it. Travel, waiting and timed actions advance the situation; inspection and combat pause it. Watch the objective in the upper-right."],
		"battle": ["Combat basics", "[b]Start of turn[/b] · Production adds resources.\n[b]Play[/b] · Pay the card cost.\n[b]Discard[/b] · Gain the displayed return and draw a card.\n[b]Play Again[/b] · Take another action without extra production.\nMost actions pass the turn to the enemy.\n[b]Win[/b] · Reduce enemy Hull to zero, win through Systems Failure or use EMP Pulse when ready and allowed."],
		"resources": ["Resources and production", "Materials (red) come from the Synthesizer. Energy (blue) comes from the Reactor. Crew (green) comes from Quarters. Each pays for matching cards; production adds reserves at the start of normal turns."],
		"defenses": ["Hull and Shields", "Shields absorb most damage before Hull. Some effects bypass or remove Shields. A ship loses at zero Hull. Repair Hull at stations or with repair cards."],
		"victory": ["Win a battle", "Reduce enemy Hull to zero, keep two production systems offline until Systems Failure resolves, or use EMP Pulse when available."],
		"system": ["Starfront Defense", "Defend the Homeworld, defeat the mothership and resolve remaining fighters and missiles to secure Starfront. You can engage it immediately; its defeat stops new launches. Liberating occupied planets is optional: it stops new launches from each planet, but threats already on the map remain. Liberating them all grants Orbital Superiority and prompts the mothership to advance; defeating enough hostile ships also prompts its advance. Follow the objective, then use FTL when ready. The first Starfront departure concludes the public playtest."],
		"assault": ["Planetary Assault", "Select a lane to direct your next card. Play or discard cards and use Pass Turn when ready for the formations to fight. Destroy the checkpoints along two lanes to win. Health and Armor belong to each formation; resource and production effects are shared across lanes. Traps react to card actions, not automatic volleys. Shield Exchange is space-only and is omitted from the assault hand. In Starfront, victory stops new launches from that planet. Defeat or withdrawal leaves the planet occupied and costs ship Hull. Check the planet panel to see whether you can retry."],
		"rewards": ["Command Center and progression", "Ship Status shows your ship and effects. Engineering spends Skill Points on expedition-long benefits and card upgrades. Tactical Archive lets you inspect, equip and upgrade owned cards. At capacity, swap an equipped card or keep the new one in your collection. Spend Salvage at stations."],
		"cards": ["Play and discard cards", "Play pays the matching resource. Discard refunds one third of the cost (rounded down) and ends your turn. Higher-tier cards become available later in battle."],
		"preview": ["Card controls", "Tactical Selection: select a card to review the forecast, then choose Play, Arm Trap or Discard. Direct Play (default): tap an affordable card once to play. Hold to preview it safely. Inspect shows full effects and upgrades. Close the preview before playing."],
		"emp": ["EMP Pulse", "Charges on normal turns. Activate it when ready and online. Hull damage can disable it temporarily. In Starfront, allies recover the disabled enemy. FTL travel is a separate action."],
		"failure": ["Systems Failure", "When two or more production systems reach zero, restore enough production within three of your own turns or lose."],
		"allocation": ["Power Allocation", "Favor Offense, Defense or Systems in future draws. Balanced uses ordinary weights. Your current hand stays unchanged."],
		"effects": ["Card effects", "Drain removes resources. Steal transfers them. Sabotage reduces production. Swap exchanges resources. Traps reserve a hand slot until triggered or disarmed. Check the effects panel for durations and triggers."],
		"modifiers": ["Battlefield conditions", "Inspect the condition in the enemy briefing before entering combat. Select the condition in battle for its effects."],
		"station": ["Trading stations", "Services offers repairs and preparations. Research develops your ship. Arsenal offers cards for Salvage. Check prices and duration before confirming."],
		"installation": ["Turrets and decoys", "Buy Kinetic Turrets at the Trading Outpost. Select Turret above Command Center and confirm a clear location to deploy stored stock. Turrets support nearby combat and intercept missiles. Decoy redirects nearby hostile ships; place it within the shown range."],
		"warzone": ["Warzone", "Support allied fleets and capture supplied territory. Use the Lattice to check connections. Hold to Wait advances strategic time. Capture and consolidate the final objective to secure the system."],
	}
	if BuildProfile.overdrive_enabled():
		chapters.overdrive = ["Resource Overdrive", "Spend %d of your linked resource to gain %d Shields or deal %d damage. Charging takes your action; the effect releases next turn. Shield Boost requires online Shields." % [
			ProgressionActions.OVERDRIVE[0].cost, ProgressionActions.OVERDRIVE[0].shields, ProgressionActions.OVERDRIVE[1].damage]]
	var icons := PackedStringArray()
	for key in ["hull", "shields", "materials", "energy", "crew", "synthesizer", "reactor", "quarters", "salvage", "travel", "jump"]:
		icons.append(Style.icon(key, font) + "  " + Style.meaning(key))
	chapters.icons = ["Icon Legend", "\n".join(icons)]
	return chapters


static func text(font: Font, section: String = "") -> String:
	var chapters := sections(font)
	var title := "[font_size=28][b]GAME REFERENCE[/b][/font_size]"
	if chapters.has(section):
		var chapter: Array = chapters[section]
		return "%s\n\n[b]%s[/b]\n%s\n\n[url=index]All topics[/url]" % [
			title, chapter[0], chapter[1]]
	var lines := PackedStringArray([title])
	for group in [["First expedition", ESSENTIALS], ["Combat details", ADVANCED]]:
		var links := PackedStringArray()
		for key in group[1]:
			if chapters.has(key): links.append("[url=%s]%s[/url]" % [key, chapters[key][0]])
		lines.append("[b]%s[/b]\n%s" % [group[0], "  ·  ".join(links)])
	return "\n\n".join(lines)
