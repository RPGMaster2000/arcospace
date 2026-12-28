extends "res://tests/six_ship_gameplay_simulation.gd"
# Baseline 6b9297b: exact per-battle states, clocks and diagnostic counters.
# All six player profiles × six modifiers × two seeds, against the first expedition enemy.
const EXPECTED = [
	"d4fb32b4df13c1aa1875783bbc9c80da171e74a11bfd5fd40ae79e880b2d923d",
	"c0fc1202c1a18e4d7e4f98b86a1cd9a89b83e46272e56854e4cec37e1f5cc47a",
	"a5e7b4b09688df3bd7c675c529bc08ffc03b25eb887c14ae4b1001718e937a03",
	"44d968b6167bd9de583fcd60271bb667894213b8f3c86e5b5c64ebbe48b2f867",
	"8279d14d07200660f4da3d9079e3bfd2266230d9bd6e0cebc25a815f73bdb89a",
	"562174908dd976754efd86ea3036efb987f81d9cc7ad02f5a892cc4595c0ce08",
	"8872ae37212b089256ec26fa751c04c49571841dd73b3d4f3a32af011c980e17",
	"45289f4dfcdcddb49beeb9a99397789568f8d6a89a753a2f4a27bbdb16303448",
	"3070f7a212143c3fa248953ca41ae8c6c812342f6993ab151e1be83aef42b91f",
	"80f3cc830a07e5f7dc4b2080a4af1ae9333c601e88b03d3238e01b8218a111d8",
	"f68c8a668b6c8e637cf685b285048810f300b16b30212004e77df18ed0f17e90",
	"82e05b3a733cd6f92ffb9a112d49977a638e6a80ad6a9b0fe33b3b8e9426b8e7",
	"029457a604a5a670694ed490316bf01cc5eae1a004466c95ec56865e66bce6e8",
	"0811d7baa1c15a5c1a3c81c82bf9f57a13509552dd7fd58420450c8fb83161cb",
	"70ecd601fd8ba2dccce23f8473041800f863f31bc092ac80877c125f0b25291d",
	"eeb7b3163379ebae8281cab353252ec3445f1f361378b178659541a8d7b7cf15",
	"37ab231d2bcfd37ad5f89a2ba586d6cd52c689a07e84b88a6ceadb32a313dc49",
	"41e9c188f4790135681e8bbcc65eee1b765ab28566fa5d77c40f72fa60b10915",
	"da32b65c650586df580fa17d74b476640903b21a2af4ccba293d4c7490f3dbba",
	"fcded8e7db1142f2389968c625a04ec0c403ec8acbd660289f4e91a5a552c389",
	"78ed1fbecd721ee6dbc86e6795207b24d827e7c20b9debb2eed2a2c11789f7ea",
	"8b4acef21a68773b3e9f2b45a897a167c18c59bb5034a3746ce28c9c4c13bcc0",
	"ab019ecac3623826818316edde5cb807188ff7d5a48ea07a1a19b47560fac25b",
	"eb1deb688948cc2dcce6af2f17c92d26f4adbc73d5b64c970113414ae97a32b7",
	"bb0e832e78441ca0821d0f1b70992378730d746e24152e312de0c3969b21a5e8",
	"55a591b0adda1d467597a40bad52c3b6c07473a9da3de973a01e6e8cc726b673",
	"389e24a94a8ebfb0eea6b1919c5493d07934312ef69ebf880112019da2248583",
	"f35e48a01b122c2171bbabb8f150d88f8e60710a848ec855d4402b71aa5b3ed9",
	"7cf16b81a21b32cbd1214311838789b6df1ba6fd97897681f8c5621d4294764a",
	"fbde031d2c425b05c86c843992ea2e9d8a5872933b19abdbdebdc2d4feea6eff",
	"b3840d6db0097338ee116f6b0ba8352616f14e5e9810bbe48ec48f72608a404e",
	"c95fb491365a9c52d1425ef665c23c98d1ee8c96f2695c80035b344763524e54",
	"770dc070563983037cdc60162e95f0a66f3cefbc503634128e09cc57b851b447",
	"afdfdb075268457dfd020115218dcf611565360f7dbc6585cffa2053e1ca5097",
	"8a030a87157ee6b5f35714f938ae7a3d2f0c60f106a3b61f11670418bc3f6b56",
	"b8a7d4830d2f38ff0265d54a53c08fc365eaef4e0fb3fbaee28871eb4fccfbfe",
	"3c603c37fb07d4bb88d21dc7c0fdd44265107e069596aeab913b7878410998f9",
	"2f419a82602d6824ba37e7faadaf20065cbd1e379728699b1207dea1296b11d9",
	"9fd374f5703602af028e5bd9089d65118576d44e3bd999baba93f36790bda1b2",
	"954417f21fcaadd5d6a5c9e31c2ae79fd1b5f2441afc6ca9f5da2c7ff6059a44",
	"c32832f98a2543951b03ec8418e8bf2bb7dda25ef3e60a5aebcc8f437a3b4d53",
	"2bb8c4e23cbcb9713156b850fc9d564197901bb3685d69b9bf4d97291157a332",
	"e2d7df92e6c157cfc8dc86fe6708b0fc0be8ae308255f04fc0206829b4602511",
	"424cd97617c912ed71832939a1663bd0b474a5fe0ff407c403af5aeea0b743e8",
	"e454d9bb96b2609e768e4a533a1219959b5eb84f816e6790b8cf3c70e075e897",
	"66bc5a40c814ebd7f3cdaff49b80c2252e30225cb511882d92fee5feaa728794",
	"9c688be797dd909fc0b722d7a80d414746ae5e1cfefdd40e689e03fe18471801",
	"f71c7d90ed84663219be5f178dbccd02d8ee2af75596ec936843296cecfbcd5c",
	"118799de9fedf4675748bfc0246f45eccc099e1693759588d216f21e46e69b59",
	"2a3b7cb704e1474cebb5e2a0dfe44d0fd1aaab3e5a11cbcb1858856a5d76999e",
	"c2a283ffc323826d7c2d1c9411485cff4ef9215602334f4c2ff9269be8cc7787",
	"2d7f0b7aeea7063e5ffcf2586a8359f7795ed32ef52d1267c896041a182cd15c",
	"bca1bc09f1da2253cc90cf439dfec4f1d669d6652525729e57657b7b674076d1",
	"190a08776de3375356dbeca80454e16d714dbad9c037b1789c9f808a101d7cec",
	"136563a7673d0b50f3690c79fbb909b7f9c5d8badf5df2a998cd8291aadd24f1",
	"399aa0819dd77dcf19ce68cf3118091a343a32d865001482a47c2c5ab838a241",
	"6da24eb501824dbfe9ae2d054da0674a57e623c9715a8a8939b3116b8ecf8bc9",
	"432bb778dd9f075c3c89106670cabce88528c1412dfa62ca4b9f831b42d44bac",
	"5fa7e2db277e5e2406332d7b1da3f8813f95c7b8f3b3e77fc5c3075ba83105ca",
	"3b3046e677b25fd57ecf4a159c0b63cdeca845128df9116c42d599e25832c93c",
	"c3b77ca46affea386d6821d213f7a3f102483d6d486d6acb9d012eff9e609d1d",
	"1cdff846e1ef3aeda29ba664348fa64eb5347d3b75363d46e3efb246b9627109",
	"79b9b9d4393f64f1bfb8a66cdb103076f7354d7d3540d3f823d1bdb42de1f116",
	"4c97a0ffbbea9c5efaccbaeb565a6d05e8d46f7738409c5ec96082174fd9f8b4",
	"9c17029b1febadc7678f2d81ed3ddde3a91427faf4e35d893f9e128067756a3e",
	"50cf2d7119e0392421132391eba722ba2d057c2bede8647ec896139cb9628e07",
	"b1491331fda26ba6fc35e490f19ed3ce4821e3bc8bda09eb84a347e8a5bdcaa8",
	"fcaf51cef1bdf66a18568a8a8757a6f7995feac40fa643af8a72b9af29f5e0d1",
	"b0b41c2d928ff2b652ad9895d69457e607a53d629eb5292c49a4a3d638151109",
	"1415d46d06811d25cfac27df679b76cc2e49c3f6255d67b9421157c1848e72d5",
	"a21d4cd53b7d8b2ebbfeb044e977c668bb671043c23b4b9ce6cd6dc676a4dbfc",
	"c979c5f1ce0285f7f82584deba9b1e406c8f71f58f5dd166fd379a465e98980a",
]
const SkillHistory = preload("res://tests/fixtures/skill_card_history.gd")
var trace: Array = []

# 6b9297b valued all shield points equally. Keep the historical decision
# inputs here, just like the old storm sequence and card identities below.
class HistoricalAI extends "res://scripts/enemy_ai.gd":
	func _shield_delta(before: int, after: int) -> float:
		return float(after - before)

func make_ai() -> Node:
	return HistoricalAI.new()

class HistoricalModifier extends "res://scripts/combat_modifier.gd":
	func begin_round(round_number: int) -> String:
		var before := rng.state
		var starting := STORMS.has(kind) and not active and round_number >= next_round
		var notice := super.begin_round(round_number)
		if starting:
			rng.state = before
			ion_factor = 2.0 if rng.randf() < 0.5 else 0.5
		return notice

func make_modifier() -> Node:
	return HistoricalModifier.new()

func outcome(states: Array, clock: RefCounted) -> String:
	trace.append([states.duplicate(true), clock.remaining.duplicate(true)])
	return super.outcome(states, clock)

func run() -> void:
	var index: int = 0
	for current_ship in Ships.PLAYERS:
		# Frozen pre-signature baseline: compare the original 28-card configurations.
		# Siege Doctrine is a new public profile, not the 6b9297b profile.
		# Keep every historical digest intact, including Titania.
		var historical_ship: Resource = Ships.TITANIA_LEGACY if current_ship == Ships.PLAYERS[Ships.TITANIA_INDEX] else current_ship
		var player: Resource = historical_ship.duplicate(false)
		player.starting_cards = historical_ship.starting_cards.filter(func(card: Resource): return card.signature_ship < 0)
		# Reconstruct the frozen pre-specialization identities before earlier legacy swaps.
		var library = preload("res://scripts/cards/card_library.gd")
		for slot in player.starting_cards.size():
			var card: Resource = player.starting_cards[slot]
			card = library.TACTICAL_STARTER_LEGACY.get(card.identity_key(), card)
			card = library.TRAP_STARTER_LEGACY.get(card.identity_key(), card)
			card = library.PERSISTENT_STARTER_LEGACY.get(card.identity_key(), card)
			player.starting_cards[slot] = library.STARTER_LEGACY.get(card.identity_key(), card)
		if player.ship_name == "Ganymede":
			var slot: int = player.starting_cards.find(preload("res://cards/47_siege_charges.tres"))
			assert(slot >= 0)
			player.starting_cards[slot] = preload("res://cards/06_shield_disruptor.tres")
		elif player.ship_name == "Thunderbolt":
			var slot: int = player.starting_cards.find(preload("res://cards/53_capacitor_overload.tres"))
			assert(slot >= 0)
			player.starting_cards[slot] = preload("res://cards/44_desperate_conversion.tres")
		for slot in player.starting_cards.size():
			player.starting_cards[slot] = SkillHistory.card(player.starting_cards[slot])
		var enemy: Resource = Config.enemy_ships[0].duplicate(false)
		var enemy_cards: Array[Resource] = []
		var authored_enemy_cards: Array = Config.enemy_ships[0].starting_cards
		# An empty authored pool normally draws the entire non-signature base library.
		# Materialize that same ordered pool for this historical trace so the fallback
		# cannot accidentally draw a newly rebalanced live definition.
		if authored_enemy_cards.is_empty():
			authored_enemy_cards = library.BASE_CARDS.filter(func(card: Resource): return card.signature_ship < 0)
		for card in authored_enemy_cards:
			enemy_cards.append(SkillHistory.card(card))
		enemy.starting_cards = enemy_cards
		player.set_meta("legacy_draws", true)
		for kind in range(6):
			for seed_value in [1, 7]:
				trace = []
				var record: Dictionary = play_match(player, enemy, kind, seed_value)
				var digest: String = JSON.stringify({"record": record, "trace": trace}).sha256_text()
				assert(digest == EXPECTED[index], "Trace mismatch: %s modifier %d seed %d" % [player.ship_name, kind, seed_value])
				index += 1
	print("Combat trace parity: %d exact baseline traces passed" % index)
	quit()
