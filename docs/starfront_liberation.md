# Starfront planetary liberation

New Starfront systems start with four roaming fighters, one or two enemy-occupied planets (75% chance of two) and a visible mothership. Travel and interceptions operate on the existing strategic clock. Occupied planets launch missiles and fighters independently. Their red halos become blue after liberation. A liberated planet stops producing threats immediately. Its deployed missiles and fighters remain active. The mothership is always engageable and defeating it secures Starfront, including when occupied planets remain. The public System 1 FTL ending and Warzone progression use the existing completion flow.

## Rules and tuning

Edit `resources/starfront_rules.tres` in the Inspector. The resource uses fractions of the existing player speed and maximum integrity, and strategic seconds for clocks. First missile launches occur at 8–12s, subsequent launches at 15–20s. First fighters at 20–30s and additional fighters at 35–45s, with two active fighters per planet. Missile and fighter speed is 80% and 90% of base player speed. The mothership advances at 25% of base player speed after six actual ship defeats or full liberation. On arrival, fighters attack for 8% maximum integrity every 10s and the mothership attacks for 15% every 5s. Missiles deal 5% on impact. The approach to the homeworld grants an interception window.

Space battle victories spend 3s, assaults 5s, direct interceptions 1s. The existing precision/EMP interception discounts scale with that base. Travel spends covered distance using its established speed. Shopping and deck, skill and settings interfaces pause strategy. Existing noncombat PoI operations retain their declared time costs. The strategic event loop resolves swept contact and missiles using the existing ordering, then stationary attacks and production at due times. Mothership victory ends the sector immediately. Other encounters may win their local battle and still lose the expedition if the homeworld falls during the committed return time.

## Assault encounters

Approach an occupied planet and select Planetary Assault. The existing six-card hand, checkpoints, camera and settings are reused, including equipped upgrades, commander production, resource and Shield bonuses, and compatible card-triggered skill passives. Ground Health is independent of ship Hull. Once-per-battle passive use is shared across fronts. Six seeded environment presets share identical geometry and combat rules. Marauder, Sentinel, Reclaimer and Rustjack provide existing enemy pools, independently selected from the environment. The retry seed, name, environment and deck are retained.

Victory grants three ordinary Starfront destruction rewards, including the standard defense salvage bonus, one skill point when using the skill grid and one weighted bonus (hull repair, card upgrade, salvage or card choice). Unavailable choices are removed from the distribution. A loss or withdrawal applies 15% of maximum ship Hull, with a minimum surviving Hull of one, and starts a 10s strategic retry cooldown after the encounter's time cost. Retries can be disabled. The planet stays occupied and producing. Full liberation grants Orbital Superiority (+30% resolved attack-card damage against the mothership), using the existing attack modifier and rounding convention. Existing research advantages can still apply.

## Save compatibility

The existing Defense save includes an additive invasion record with ownership, reward receipt, planet assignments, launch clocks, fighter reserve identities, stationary attack clocks, defeat count, RNG and retry state, including permanently locked failed assaults. Eligibility for Orbital Superiority is derived from the initial planet ownership ledger. Active ground encounters checkpoint their entry state. Continue restarts the same seeded encounter, while committed outcomes cannot be rewarded again. Existing older generated sectors load with their original pressure and convoy rules until the next generation so their roster, objectives and historical saves remain intact. Newly generated invasion sectors replace pressure-driven reserves and later convoy escalation. Explicit historical Developer Testing formation/convoy scenarios retain their original rules.

The developer-only standalone Planetary Assault remains temporary. The frozen browser playtest is pinned independently.

## Verification

Run `godot --headless --path . --script res://tests/starfront_liberation_test.gd` and the existing Planetary Assault regression. Run the scene checks in Compatibility and Mobile rendering modes for desktop verification. Phone touch, reduced-motion experience, audio and practical deck balance require device playtests.

A four-seed idealized strategy probe assumed victories in every combat and used actual movement and action timing. Direct mothership routes finished at 100% Homeworld integrity, liberation-first routes at 68–100%, and routes clearing the opening fleet before liberation at 85–90%. Adding 30 strategic seconds of detours before intervention caused Homeworld destruction in every sample. These outcomes show a strong cost for delaying defense, while the middle and thorough-play balance bands still need representative playtesting.

## Developer-only battlefield preview

From the title screen, open Settings → Developer Testing → Planetary assault prototype → Battlefield. Select any of the six stock maps or **Copper Canyon · LiteTerrain trial**, then Launch assault. This does not start or overwrite an expedition. The copper terraces and horizon use a fixed LiteTerrain seed. This preset alone has three distinct routes: the north **Relay Ridge** climbs a sandstone shelf past relay masts, the central **Command Road** bends through two armored gantries, and the south **Refinery Ruins** threads between broken walls and machinery. Three checkpoints per route and the encounter rules are unchanged. The lane buttons identify ally (ALLY) and checkpoint defender (DEF) strength as current Hull (H) and Armor (A) on all presets.

Copper Canyon uses a closer, wider perspective camera and temporarily allows a full orbit, lower tilt and wider zoom and pan. Other presets keep their previous camera. Right-drag or use the existing two-finger twist/tilt gestures; wheel or pinch to zoom. For a device comparison, use the same deck on Desert world and Copper Canyon. Check the first-load hitch, visibility of checkpoint markers at the default view, and framing at the wider angles. This is a bounded visual trial, not an open-world terrain or an Android performance claim.
