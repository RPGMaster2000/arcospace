# Expedition Skill Progression balance

The audit compares upgrade opportunities on matching reward sequences and compares combat builds in the shared combat resolver. The reward trace is a deterministic scenario. It does not estimate how often particular encounters or discoveries appear in a randomly generated campaign.

## Upgrade opportunity parity

| Checkpoint | Previous combat allowance | New SP and potential upgrade entitlements |
| --- | ---: | ---: |
| First two standard wins | 4 | 4 |
| First two standard wins and one ordinary card discovery | 4 | 5 |
| Mid-System 1 thorough path after one Elite | 7 | 8 |
| Minimal System 1 complete | 7 | 9 |
| Thorough System 1 complete | 14 | 20 |
| Minimal System 2 complete | 14 | 18 |
| Thorough System 2 complete | 28 | 40 |
| Minimal System 3 complete | 21 | 27 |
| Thorough System 3 complete | 42 | 60 |
| Minimal System 8 complete | 56 | 72 |
| Thorough System 8 complete | 112 | 160 |

The minimal sequence uses two standard wins and a Boss. The thorough sequence adds two Elites, a Chasedown, two ordinary card discoveries, an exceptional discovery and an EMP escape. Both sequences credit system completion. The previous figures represent the upgrade option the game offered. A player could instead choose acquisition. The new totals include SP that still have to be spent on nodes. A completed grid converts surplus directly.

## Combat sample

Godot ran 504 deterministic matches. Each of six ships used seven builds against Marauder, Reclaimer and Sentinel Dreadnought. The four seeds paired normal combat, Solar Flare, an Ion Storm and Nebula Interference with the same modifiers across builds. The Nebula sample permits EMP escape. The test uses the real card resolver, trap reactions, production, draw pool, AI, Systems Failure and deterministic RNG. Opponents vary by system and rank. Their strength is independent of acquired nodes.

| Build | Purchased nodes | System | Conventional wins | EMP escapes | Defeats | Round limits | Mean rounds |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Starter | 0 | 1 | 16 | 14 | 40 | 2 | 22.0 |
| First two standard wins spent | 4 | 1 | 19 | 13 | 35 | 5 | 25.9 |
| Starting discipline | 13 | 1 | 32 | 12 | 24 | 4 | 26.0 |
| Universal Engineering | 13 | 1 | 31 | 15 | 21 | 5 | 30.1 |
| Early cross-specialization | 20 | 3 | 37 | 13 | 19 | 3 | 22.2 |
| Minimal exploration | 9 | 3 | 23 | 15 | 34 | 0 | 22.3 |
| Mixed late expedition | 43 | 8 | 45 | 14 | 12 | 1 | 18.5 |

The specialization set exercises Thunderbolt offense and traps, Titania recovery, Ganymede production, Callisto Shields, Orion denial and Endeavour replacements. It recorded 116 once-per-battle activations and six player turns with no affordable card, compared with 67 such turns in the starter sample. Across all builds the median Hull loss was 12, 20 losses and nine wins ended through Systems Failure, and the player played 525 Tier II and 63 Tier III cards. The highest observed ending production across three systems was 30. The largest starting production in a single resource family was four.

The 100-round limit accounted for 20 of the 504 samples. Late builds won more often and finished faster against the stronger profiles. Callisto and Ganymede performed less consistently in the opener or under the minimum-exploration policy. The three-profile sample includes a Boss in one third of matches and one automated policy per ship. Human routes, high-investment defensive combinations, and faction-specific matchups need broader playtesting before adjusting early ship balance.

## Values and trade-offs

The initial node amounts, reward rates and service prices are retained. The eight completed prototype upgrades increase their existing effects at the printed base cost. Grid opponents from System 4 cap tactical variation at 0.16, so their established scoring weighs more heavily than their random variation. Existing rank, system and faction escalation still determine their stats and eligible decks.

At full initial stock, the 12-Salvage Random Arsenal has about an 80% chance to offer at least one Tier II card. It is often cheaper than buying a specific Tier II identity. The once-per-system limit and random selection are its trade-offs. Watch how frequently players take the offer, how often they then buy from the visible merchant, and whether the 12/18/24-Salvage Shield prices compete with desired repairs and research. The combat sample did not model human Salvage allocation or merchant buying preferences.

To reproduce, run `godot --headless --path . --script res://tools/skill_progression_audit.gd -- user://skill-progression-audit.json 4`. Its JSON includes the matched campaign reward traces, per-match modifiers, passive activations, hands without affordable cards, trap outcomes and tier usage.
