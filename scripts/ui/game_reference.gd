extends RefCounted
## Contextual links use stable keys so the same reference serves menus and battle help.
const BuildProfile = preload("res://scripts/build_profile.gd")
const ProgressionActions = preload("res://scripts/combat/progression_actions.gd")
const Style = preload("res://scripts/ui/encounter_presentation.gd")
const WIN_BATTLE := "Reduce enemy Hull to zero, keep two production systems offline until Systems Failure resolves, or use EMP Pulse when available."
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
		"hand": ["Tactical commands", "Seek draws from the named group if available. Replace swaps another eligible card without a refund.\nScan reveals one card for up to two enemy turns. Jam prevents play on the next enemy turn but allows discard. Scramble replaces a card. Both target the scanned card first, otherwise a random eligible card. Armed traps are protected.\nTactical commands share one Play Again per turn."],
		"start": ["Choose a ship", "Your first expedition starts with Endeavour. Secure System 1 to unlock the other five ships. Settings → Skip Tutorials makes the fleet available immediately."],
		"map": ["Move and inspect", "Tap a destination to travel. Hold its marker to inspect it safely. Moving, waiting and timed actions advance the map. Combat pauses movement, but resolving the encounter can still cost strategic time."],
		"battle": ["Combat basics", "[b]Direct Play[/b] · Tap an affordable card to use it. Hold to preview first if you like.\n[b]Normal turn[/b] · Production adds resources. Play or discard a card, then the enemy acts.\n[b]Play Again[/b] · Take another action this turn. You gain no extra production or EMP charge.\n[b]Win[/b] · " + WIN_BATTLE],
		"resources": ["Resources and production", "The Synthesizer produces Materials, the Reactor produces Energy and Quarters produce Crew. Pay from your matching reserve. Raising production increases future income. It gives no immediate resources on its own."],
		"defenses": ["Hull and Shields", "Shields absorb ordinary damage first. Penetrating damage bypasses them up to the stated amount. Removing Shields alone cannot damage Hull. At zero Hull the ship loses. Shields reset for each space battle. Repair lasting Hull damage with cards or at a station."],
		"victory": ["Win a battle", WIN_BATTLE],
		"system": ["Starfront Defense", "Keep Homeworld integrity above zero. You can attack the mothership immediately. Defeating it stops all launches. Clear surviving fighters and missiles to secure Starfront. During Command Collapse, fighters slow down and surviving forces start with weaker defenses and production. They yield less Salvage. Missiles remain dangerous.\nLiberation is optional and remains available after the mothership falls, even once FTL is ready. Each liberated planet stops launching, but threats already on the map remain. After the system is secured, retry cooldowns no longer block ground assaults; the ship Hull penalty still applies on defeat. One in five new fighters pursues your ship instead of Homeworld, at your travel speed; only these can force an encounter. Other contacts may be declined. Liberate all planets for Orbital Superiority against the mothership. This also prompts it to advance, as does defeating enough hostile ships.\nFinish pending choices, including paid Random Arsenal offers at the Trading Outpost. Your first FTL Jump ends the public playtest."],
		"assault": ["Planetary Assault", "To win, advance along two lanes. Clear three checkpoints per lane with your formation still alive. Secure two to guarantee victory; claim it or clear the third for +30% rewards and an extra card upgrade. Lose two lanes and the assault fails.\nChoose a lane for damage, repairs and Armor. Health and Armor belong to each formation. Resources and production are shared across lanes. Shield Exchange and traps stay in space.\nPlay, discard or pass. After the enemy turn, active formations fire simultaneously.\nWinning stops launches from this planet. Losing or withdrawing before securing two lanes costs Hull and leaves it occupied. Check the planet panel before retrying."],
		"rewards": ["Command Center and progression", "Ship Status shows your ship and effects. Engineering spends Skill Points on expedition-long benefits and card upgrades. Tactical Archive lets you inspect, equip and upgrade owned cards. At capacity, swap an equipped card or keep the new one in your collection. Spend Salvage at stations.\nHull Recovery Bonus: finish above your starting Hull to gain extra Materials, Energy and Crew next battle. Production Advantage Bonus: exceed the enemy’s total production to gain extra starting Shields. Allied support may reduce rewards; modern mothership battles award neither. The victory receipt shows actual amounts."],
		"cards": ["Play and discard cards", "Pay the displayed cost from the matching reserve. A tax applies before an eligible discount. A card with Play Again and a positive printed cost still costs at least one.\nDiscard ends your turn and returns one third of the printed cost, rounded down, before bonuses. Disarming a trap spends your action without a refund. Higher tiers enter the draw pool later in battle."],
		"preview": ["Card controls", "Tactical Selection: select a card to review the forecast, then choose Play, Arm Trap or Discard. Direct Play (default): tap an affordable card once to play. Hold to preview it safely. Inspect shows full effects and upgrades. Close the preview before playing."],
		"emp": ["EMP Pulse", Style.EMP_ACTION + "\nGain one charge per normal turn while online. Hull hits can stop charging and firing for five turns. You keep your charge. The mothership requires more charge.\n[b]Resist[/b] reduces the risk of that interruption. The chance is 5% per point of Hull damage from a hit, capped at 60% before resistance. Negative resistance raises the risk.\nIn Starfront, disabling a fighter earns recovery Salvage instead of destruction rewards. The invading mothership drops no battle loot.\nEMP Disruption spends one stored next-battle charge to intercept a missile on the map. " + Style.FTL_ACTION],
		"failure": ["Systems Failure", "Two or more production systems at zero start a three-turn countdown for that ship. Get at least two systems online before the end of its third turn to cancel the countdown. Extra actions do not advance it."],
		"allocation": ["Power Allocation", "Favor Offense, Defense or Systems to make matching draws more likely. Balanced restores the usual odds. Your current hand, reserves and production stay the same."],
		"effects": ["Card effects", "Drain removes resources. Steal transfers them. Sabotage reduces production. Swap exchanges resources. Traps reserve a hand slot until triggered or disarmed. Check the effects panel for durations and triggers."],
		"modifiers": ["Battlefield conditions", "Inspect the condition in the enemy briefing before entering combat. Select the condition in battle for its effects."],
		"station": ["Trading stations", "Use Services for repairs and preparations, Research for ship improvements and Arsenal for cards. Buy a listed card at the Black Market or try Random Arsenal. Random Arsenal charges when it reveals the offer. Return to choose a card without paying again."],
		"installation": ["Strategic equipment", "Buy Kinetic Turrets at the Trading Outpost. To use stored stock, open Inventory beside Salvage. Select Kinetic Turret or Tactical Decoy, then Deploy. Confirm a clear location for a turret or a point in range for a decoy. Turrets support nearby combat and intercept missiles. Decoys redirect nearby hostile ships. Disruption Pulse slows hostile ship travel by 40% for 12 strategic seconds. Ion Pulse immobilizes a selected hostile ship in range for 10 strategic seconds. Pulses are stored, single-use, and can be found at sites or bought at the Trading Outpost."],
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
			if key == "warzone" and not BuildProfile.developer_tools(): continue
			if chapters.has(key): links.append("[url=%s]%s[/url]" % [key, chapters[key][0]])
		lines.append("[b]%s[/b]\n%s" % [group[0], "  ·  ".join(links)])
	return "\n\n".join(lines)
