# Starfront Defense playtest audit

This pass covers the locked first system through departure or defeat. Integration branch `fix/starfront-playtest-pass` includes main through `fe8294a998e594fb992a83893a9f391b388ff4dc`. The branch started at #372. Merge `877d5eb` incorporates #373 and #374, including the opening rules, Black Market and existing transitions. Main has already promoted Siege Doctrine Titania to the normal roster. The pass preserves that decision, the legacy save profile and the existing developer gates. No independent tuning, renderer changes, soundtrack changes or historical fixture edits.

## Findings and changes by state

Priority 1 covers crashes and lost progress. Priority 2 covers blocked actions or guidance that could change a player's decision. Priority 3 covers legibility and presentation. Commit IDs identify the changes and associated tests.

| Priority | State and reproduction | Result after the change |
|---|---|---|
| 1 | Win an occupied world in a fresh skill-grid run. Seeds 1 and 5 produced unsavable card and upgrade decisions. A paid Random Arsenal offer could also conflict with the reward. | `7d233ce` validates the pending decision against the liberated planet, ownership, choices and paid reservations. Save and Continue preserve it. A full equipped deck keeps the acquired card and offers a swap. Declining keeps ownership. Clears stale site receipts and labels overflow correctly. |
| 1 | Free the expedition during the victory orbit. The rendered battle capture hit a detached control in release_focus and then signal 11. | `786ac8f` stops the director's exit callback from rebuilding the map during teardown. The same capture finished with 96 frames. The departure test also removes the live scene and verifies the committed save and RNG. This establishes a teardown failure, without establishing how often players encountered it. |
| 2 | Open a fresh locked source profile or Continue an unfinished lesson. All ships were available and the welcome lesson was missed. | `12a26ed` applies the normal unlock and tutorial profile. The journey enters drydock through the title action. Skip Tutorials, saved card interaction and developer testing remain separate. |
| 2 | Inspect a planet or missile before committing. A generic header hid the planet's identity. A second tap could reopen it during entry. | `8c4d413` uses the existing holographic panel, live launch clocks, assault time, capped Hull loss, interception requirements and actual strategic time. `f7e590c` preserves cancellation when a different ordinary site replaces a suspense reveal. |
| 2 | Compare a battle result to the map after an EMP win, Systems Failure, final fighter or Homeworld loss during return time. | `9dcd187` identifies the correct target, cause, remaining threats and expedition outcome. `8c4d413` aligns the mission, routed arrival estimates, missile status and outstanding paid offer with FTL eligibility. |
| 2 | Compare card faces, inspection, upgrades and the selected formation after spending a tactical extra action. | `c7d73c1` corrects generated and authored wording, condition order, hand effects and ground aliases. The existing parity baseline still checks 2,220 checkpoints. A separate copy fixture records the earlier description inputs to mixed hashes. |
| 2 | Visit a repair site one Hull short, refresh a stronger bonus, inspect a discovery or compare remote and docked station services. | `178bae8` shows the actual repair in offer and receipt, combined production and duration, skill-grid overflow, service timing, plating and preparation limits. `da33088` retains the color distinction between income and reserves in the UI regression. |
| 2 | Block a temporary save write, then press Back from the error above paused Settings. | `87c7805` distinguishes a failed new run from a retained save, shares a styled notice with preference failures and closes only the notice. The underlying menu stays paused. |
| 3 | Read overlapping opening contacts or inspect the 686-pixel contact screen. | `d175a87` relocates or suppresses optional captions without moving targets. `38980c1` fits the location to the measured text and wraps enemy tactics. |
| 3 | Consult the tutorial or Reference, inspect drydock EMP stats, then revisit the public ending. | `9f2163f`, `8f4e737` and `59f03cb` clarify the terms below, keep the locked index relevant and explain Continue versus New Expedition. Double activation of Return to Title and Continue reopens the same summary and balance. |

## Terminology and before / after examples

| Earlier wording or ambiguity | Player-facing meaning now |
|---|---|
| EMP escape, FTL or destroyed used for the same contact | **EMP Pulse** disables the ship and ends space combat at full charge. A disabled fighter yields recovery Salvage. The invading mothership drops no battle loot. Internal legacy FTL field names stay compatible. |
| EMP 14t and resist | **EMP charge** increases on normal online turns. The mothership raises the target. A hit risks five turns offline while keeping charge. Risk is 5% per point of Hull damage up to 60% before the ship resistance multiplier. Negative resistance increases risk. |
| Spend a stored EMP | **EMP Disruption** spends one next-battle charge to intercept a missile. Precision Targeting needs a Reactor upgrade. A final interception that secures the system costs zero strategic seconds. |
| Neutralize it to unlock FTL | **Liberation** stops that planet's launches. Neutralizing the mothership stops all new launches. **Command Collapse** weakens remaining forces under current opening rules. Surviving fighters and missiles can still destroy the Homeworld. **System secured** requires clearing deployed threats and surviving. Finish pending choices before **FTL Jump** ends the public run. |
| +1 Reactor, +1 Synthesizer or +1 Quarters | Increase Energy, Materials or Crew production by one. **Reserves** pay for cards. **Production** adds future income. **Power Allocation** biases future draws. A refreshed site boost keeps the stronger amount and longer duration. |
| Play Again as another turn | Take an extra action without production, EMP charge or a countdown tick. Tactical commands share one such bonus per turn. Tax precedes eligible discounts. Positive printed-cost Play Again cards retain a minimum cost of one. Discard refunds one third of printed cost rounded down before bonuses. Disarming a trap spends the action without a refund. |
| Attack draw, replace, jam or scan with unspecified expiry | **Seek** attempts a matching refill. **Replace** changes another eligible card without a refund. Ground replacement uses the first eligible card. **Scan** reveals for up to two enemy turns. **Jam** blocks play next enemy turn while allowing discard. Jam and Scramble prefer a scanned target and protect armed traps. |
| Laser Burst if Shields are zero, Kinetic Salvage per Shield damage | Laser Burst checks after its first hit. Kinetic Salvage grants one Material per point absorbed by enemy Shields, capped at four. Shields absorb ordinary damage. Penetration bypasses them up to the stated amount. Shield removal alone cannot hurt Hull. |
| Systems Failure with no recovery window | A three-turn countdown starts when at least two production systems go offline. Restore at least two online before the affected ship finishes its third turn. |
| Conquer two roads | **Planetary Assault** requires surviving all three checkpoints in two lanes. Health and Armor belong to formations. Reserves and production are shared. Active formations fire simultaneously after the enemy turn. Traps react to cards. Losing or withdrawing leaves at least one ship Hull. |
| An unspecified future continuation | **Continue Expedition** revisits the ending. **New Expedition** starts again after confirmation. |

## Local evidence and limits

Godot 4.7.2 on Windows. The guided journey exercised 48 inputs, including inspection, combat, a purchase, an upgrade and resume. Headless checks and rendered captures use different layouts and check counts. Seed coverage included 123 opening samples, seven archetypes and 70 storm systems. Three chart envelopes warrant further visual inspection. Scripted fixtures staged late states and lethal outcomes. There was no uninterrupted human playthrough covering every combination.

The first 293-script run had three failures. An obsolete production label assertion, an Android layout process that could not resolve the new storage helper during edits and an overbroad transition guard were isolated and rerun successfully. The guide, encounter, results and FTL captures used desktop OpenGL Compatibility. The terrain suite also ran on desktop Forward Mobile via D3D12. Both used an RTX 3080. The suite's headless geometry and simulated inputs do not establish phone behavior. Audio routing, interruption and cue tests ran with dummy audio. Some scripts emit ObjectDB warnings at shutdown. Inspect live object counts during repeated transitions before drawing conclusions about leaks.

## Device and release checklist

1. On a clean physical Android profile, record device, build ID, safe insets and system navigation. Check drydock, locked ships, Starting Deck, Reference, long Settings text and Back at the cutout.
2. Tap to play, hold to inspect, drag and pinch the map. Interrupt a lesson, Continue it, then repeat with Skip Tutorials, Tactical Selection, Reduced Motion and Skip Cinematics. Verify a developer test leaves the normal save alone.
3. Redirect travel into contact. Cancel where allowed. Check a forced interception, a full-deck offer, a paid offer and one-Hull repair. Background and resume before and after confirmation. Verify one charge and one reward.
4. Check lane targeting and progress, Armor visibility, camera recovery, simultaneous volleys, withdrawal and retry. Listen for clipped or doubled cues during contact, victory, defeat and return. Repeat with effects and music toggled.
5. Test ship and Homeworld defeat separately. Finish the last threat, tap FTL twice, Return to Title and Continue. Confirm the same totals. Test replacement and cancellation. Verify controller focus and Back without a pointer.
6. Have the release owner verify the APK signature and upgrade over a prior installation with the same key. The debug workflow can use a temporary key. Key continuity, installation and physical performance remain unverified.

## Follow-up priorities

- **High** — Run the physical checklist, investigate recurring shutdown warnings and complete the hosted suite in Dot's queue. No signing or distribution changes are included.
- **Medium** — Observe newcomers encountering an outstanding Random Arsenal purchase at departure. Consider a shortcut to resolve the paid selection. Preview the actual ground replacement target before committing. These are interaction proposals, with current rules retained.
- **Medium** — Revisit crowded charts, extreme camera framing and small-screen compact conditional notation with testers. Check all controller paths and listen on phone speakers. Route balance observations and device frame timings to their dedicated studies.
