extends RefCounted
## Contextual links use stable keys so the same reference serves menus and battle help.
const BuildProfile = preload("res://scripts/build_profile.gd")
const ProgressionActions = preload("res://scripts/combat/progression_actions.gd")
const Style = preload("res://scripts/ui/encounter_presentation.gd")
const ESSENTIALS = ["start", "map", "battle", "resources", "defenses", "victory", "system", "rewards"]
const ADVANCED = ["cards", "hand", "preview", "emp", "failure", "allocation", "overdrive", "effects", "modifiers", "icons"]


static func sections(font: Font) -> Dictionary:
	var chapters := {
		"hand": ["Tactical commands", "Seek filters the refill for the card you played. Normal eligibility and rarity rules apply, with an ordinary refill if the filter cannot be used. A chosen replacement swaps another card without a discard refund. Scans appear in the enemy drawer and expire when the card moves or after two enemy turns. Jam prevents play for one turn and leaves discard available. Armed traps cannot be targeted."],
		"start": ["Choose a ship", "The guided expedition begins aboard Endeavour. Completing System 1 unlocks the rest of the fleet for future expeditions. Skip Tutorials in Settings makes all six ships available immediately. Compare Hull, supplies and the starting deck when choosing a ship."],
		"map": ["Move and inspect", "Select a destination to plan travel. Travel, waiting and timed actions advance the map. Planning, inspection and card battles pause it."],
		"battle": ["Combat basics", "[b]Start of turn[/b] · Your production supplies Materials, Energy and Crew.\n[b]Play[/b] · Pay the card’s resource cost. The enemy acts next unless the card says Play Again.\n[b]Discard[/b] · Gain the displayed resource return and end your turn. Hold a card to inspect it.\n[b]Defend[/b] · Shields absorb most damage before Hull.\n[b]Win[/b] · Break the enemy’s Hull, outlast their Systems Failure or use EMP Pulse when available."],
		"resources": ["Resources and production", "Materials pay for red cards, Energy for blue and Crew for green. At the start of your turn, Synthesizer makes Materials, Reactor makes Energy and Quarters makes Crew."],
		"defenses": ["Hull and Shields", "Shields absorb ordinary damage before Hull and have no fixed capacity. Hull damage bypasses Shields. At zero Hull you lose. Repair Hull between battles when you can."],
		"victory": ["Win a battle", "Bring enemy Hull to zero, outlast their Systems Failure, or use EMP Pulse when the encounter allows it."],
		"system": ["Complete a system", "Starfront Defense: protect the Homeworld, neutralize the mothership and clear remaining threats.\nWarzone: support allied fleets, capture supplied territory to build War Effort, then secure the final objective.\nUse FTL when the system is secured."],
		"rewards": ["Improve your deck", "Battle and encounter rewards can add cards or upgrade cards you own. At the deck limit, replace a card or keep your current deck. Spend Salvage at Trading Outposts."],
		"cards": ["Play and discard cards", "Play spends the matching resource. Discard recovers one third of the cost, rounded down. Play again lets you take another action."],
		"preview": ["Card controls", "In Tactical Selection, select a card to review its forecast and actions before committing. In Direct Play, hold a card to preview it, even if you cannot afford it. Inspect shows full effects and upgrades."],
		"emp": ["EMP Pulse", "Charges at the start of your turns. Activate it on your turn when ready and online. Hull damage can disable it temporarily. FTL is used for travel between star systems."],
		"failure": ["Systems Failure", "When two or more production systems reach zero, you have three of your own turns to restore enough production before you lose."],
		"allocation": ["Power Allocation", "Favor Attack, Defense or Systems in future draws. Balanced keeps draw weighting even. Cards in your hand stay the same."],
		"effects": ["Card effect terms", "Drain removes supplies. Steal transfers them to you. Sabotage lowers production. Swap exchanges the named supplies. If introduces a condition."],
		"modifiers": ["Battlefield conditions", "Check active conditions before committing to a fight. Tap the condition in battle for its effects and duration."],
	}
	if BuildProfile.overdrive_enabled():
		chapters.overdrive = ["Resource Overdrive", "Spend %d of Materials, Energy or Crew to gain %d Shields or deal %d damage. Overdrive uses your action. Shield Boost is unavailable while Shields are offline." % [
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
