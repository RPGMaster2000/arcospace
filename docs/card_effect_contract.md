# Card effect contract and validation

Step 3 baseline: `30a7a9bdc308f9919316d8c3c6e3e1c53f23d7d5`, Godot 4.7.2.
No card assets, wording, balance, execution order, AI decisions, visual/audio settings,
expedition ownership or save format change in this pass.

## Ownership audit

| Responsibility | Before | After |
| --- | --- | --- |
| Editable definitions, identity and upgrade copies | CardData / cards/*.tres | Unchanged |
| Registered definitions | CardLibrary.CARDS | Unchanged; no second card registry |
| Valid effect shapes and authoring diagnostics | Implicit assumptions spread across consumers | CardEffectContract, development-only RefCounted static helper |
| Resource and production identifiers | ShipCombatState | Unchanged; shared attribute list also lives here |
| Payment, ordered mutations, RNG, condition evaluation, damage report | CardEffects / CombatExecution | Unchanged |
| Modifier timing, scaling and misses | CombatModifier | Unchanged timing; retain explicit Hull costs on misses |
| Descriptions / upgrade comparison | CardData / CardEffectText / CardInspection | Unchanged |
| Possible HUD categories | CardTargets; TacticalPreview displays them | Unchanged, read-only |
| Forecast policy, scoring, priorities, ties | EnemyAI / SystemsFailureTactics | Unchanged |
| Soft draw categories | CardPreferences / CardHand | Unchanged |
| Persistent cards and rewards / exploration lifecycle | ExpeditionDeck / ExpeditionState / Expedition | Unchanged |

`combat/combat_session.gd` does not exist at this revision. CombatExecution is the shared
execution boundary; ShipCombatState owns ship values. The validator depends only on
CardData and ShipCombatState, not scenes, UI, AI, State, Deck or live Board nodes.
No runtime caller invokes validation. Dictionaries and Resources remain the data format.

## Supported vocabulary: 27 keys

Numbers mean finite int or float, excluding bool (except legacy sabotage). The resolver
converts amounts with `int()` at its existing sites; validation never rounds or normalizes.
Signed amounts remain accepted: this is a shape contract, not a new balance policy.
No arbitrary amount cap or nonnegative-amount restriction is introduced.

| Key | Value / exact meaning |
| --- | --- |
| hull | Number: add to own Hull; later damage path clamps to zero; no capacity clamp here |
| shields | Number: add to own Shields, then clamp at zero |
| materials, energy, crew | Number: add own reserve, then clamp at zero |
| synthesizer, reactor, quarters | Number: add own production, then clamp at zero |
| damage | Number: regular attack; Shields absorb nonpiercing part, Hull clamps at zero |
| pierce | Number in [0,1]: floor(damage × fraction) bypasses Shields; inert without damage in the same dictionary |
| break_shields | Number: remove enemy Shields before damage, minimum zero |
| shield_collapse_below | Number: clear enemy Shields only if strictly below threshold |
| shield_collapse | Dictionary: clear enemy Shields; at/above threshold, chance of Shield-first self_damage |
| hull_sacrifice | Number: direct Hull cost; top-level payment requires Hull strictly greater than cost; paid even on a miss |
| self_damage | Number: own direct Hull loss, negative input treated as zero |
| self_damage_regular | Number: own Shield-first damage, negative input treated as zero; collapse backlash adds to it |
| drain | Dictionary of reserve → number: subtract enemy resources, minimum zero, before theft |
| steal | Dictionary of reserve → number: transfer up to enemy's post-drain reserve |
| enemy_production | Dictionary of production → signed number: adjust enemy production, minimum zero |
| production_other | Dictionary: own production and matching reserve change only when that reserve differs from card family |
| swap_resource | Reserve name: exchange post-payment reserves, unless it is the card's cost family (then no-op) |
| swap_shields | Bool: exchange both active Shield values |
| sabotage | Number or legacy bool: reduce every enemy production, minimum zero; true converts to 1 |
| random_sabotage | Number: if positive, reduce one randomly selected enemy production, minimum zero |
| random_gain | Number: choose one of all three own reserves, add amount |
| random_gain_other | Number: choose one of two non-cost reserves, add amount |
| random_gain_range_other | Dictionary: choose non-cost reserve first, then inclusive random amount |
| conditional | Dictionary: evaluate after this dictionary's ordinary effects, then recursively apply selected branch without another payment |

Resource names: `materials`, `energy`, `crew`. Corresponding production names, in the
same order: `synthesizer`, `reactor`, `quarters`. Direct attributes are Hull, Shields,
these resources and these production fields. Predicate lookup additionally accepts
`hull_capacity`, which is read-only in this vocabulary.

### Nested dictionaries

Unknown fields are errors at every validated nesting level. Empty reserve/production
maps and empty/default conditionals remain valid no-ops. Branches may nest without an
arbitrary depth limit; cyclic ancestor references are rejected. Shared acyclic branches
are valid. No condition is evaluated during validation.

| Structure | Fields |
| --- | --- |
| drain / steal | Any subset of resource names, numeric values |
| enemy_production | Any subset of production names, numeric values |
| production_other | Required `type` (production name), `production` (number), `resource` (number) |
| random_gain_range_other | Required numeric `min`, `max`; int(max) ≥ int(min), matching runtime conversion |
| shield_collapse | Required numeric `threshold`, `self_damage`, and `chance` in [0,1] |
| conditional | Optional `target`, `attribute`, `comparison`, `threshold`, `compare_target`, `compare_attribute`, `fraction_of`, `then`, `else` |

Conditional defaults: target `self`, attribute `hull`, comparison `at_most`, threshold 0,
branches `{}`. Targets are exactly `self` or `enemy`. Comparisons are `below` (<),
`at_most` (≤), `equal` (=), `at_least` (≥), `above` (>). Attributes must be known ship
fields. `compare_target` requires `compare_attribute` (otherwise ignored by runtime).
A `compare_attribute` uses the other live field, default compare_target self, and takes
precedence over fraction_of and threshold. When no compare_attribute takes precedence, `fraction_of` requires an explicit numeric
threshold because descriptions read it directly: threshold multiplies the subject's
specified capacity/stat. This multiplier is not a probability: values outside [0,1]
remain valid (e.g. comparison to twice capacity). Chance and pierce ARE bounded fractions.

Required collapse/range/production_other fields reflect the description and inspection
consumers as well as execution: the resolver has defaults, but those consumers index
these fields directly. Validation does not supply defaults or alter assets.

### Card-level checks

CardData's exported types already enforce int cost/tier/upgrade counters, bool play_again,
Dictionary effects and Array[Dictionary] upgrades. Validation checks nonempty title and
identity, unique registered identities, tier 1..3, family, allocation category
`offense|defense|systems`, nonnegative cost, max_upgrades 0..2 with enough definitions,
no third upgrade definition, and upgrade_level 0..max_upgrades. Extra authored definitions
may remain while max_upgrades disables access to them; all definitions are still checked.
`with_upgrade()` must return each allowed level with the same identity. It replaces the
complete effects dictionary, never adds amounts. play_again remains a separate card bool;
CombatExecution grants an extra action only on play, never discard, without extra income.
Descriptions, costs, names, tier and allocation identity remain authored as before.

## Resolution order (unchanged)

Payment precedes effects. Within each dictionary:

1. Own Hull/Shields/reserve/production changes; non-family production_other pair.
2. Own/enemy production clamping, own reserve/Shield clamping.
3. Non-family reserve swap; random_gain, random_gain_other, random_gain_range_other in that order.
4. Shield swap, collapse/risk, strict-below clear, Shield breaking, piercing/regular damage.
5. Per-resource drain then theft; all-system sabotage then random sabotage.
6. Shield-first self-damage/backlash, direct self-damage; damage-report accumulation.
7. Evaluate conditional against resulting state; recursively execute selected branch.

Dictionary iteration order does not define combat order. Descriptions deliberately DO
iterate authored order; validation preserves it. RNG draws and modifier calls are unchanged.

## Consumer coverage matrix

The contract's COVERAGE ledger has six explicit decisions per supported key; the focused
test requires identical key sets and an executable example with a target expectation for
every key. This is a review checklist, not dispatch or proof of numerical forecast parity.
`D` = existing description handling; `G` = generic signed text/upgrade comparison.
AI simulation here means CardEffects on detached copies, not modifier-aware forecasting.

| Effect | Execution | Description | Tactical targets | Modifier decision | AI | Upgrade inspection |
| --- | --- | --- | --- | --- | --- | --- |
| hull | Add | G | Own signed | Ion scale | Simulate + Hull score | G |
| shields | Add/clamp | G | Own signed | Ion; Flare reserve | Simulate + Shield score | G |
| materials, energy, crew | Add/clamp | G | Own signed; cost distinct | Ion | Simulate + reserve score | G |
| synthesizer, reactor, quarters | Add/clamp | G | Own signed | Ion | Simulate + production score | G |
| damage | Shield-first | D | Absorption categories | Ion; Nebula combat | Simulate + attack heuristic | D |
| pierce | Damage fraction | D | Damage categories | Unscaled | Simulate | D |
| break_shields | Before damage | D | Enemy Shields | Ion; Nebula combat | Simulate | G |
| shield_collapse_below | Strict check | D | Conditional clear | Unscaled; Nebula combat | Simulate | G |
| shield_collapse | Clear/risk | D | Enemy Shield; uncertain backlash | Ion backlash; Nebula combat | Worst-case backlash | D |
| hull_sacrifice | Hull, nonlethal cost check | D | Own Hull | Fixed; retained top-level on miss | Simulate payment | D |
| self_damage | Hull | D | Own Hull | Ion; retained top-level on miss | Simulate safety | G lower-is-better |
| self_damage_regular | Shield-first | D | Own absorption | Ion; not retained on miss | Simulate safety | G lower-is-better |
| drain | Before theft | D | Enemy reserves | Ion; Nebula combat | Simulate + reserve score | D |
| steal | Transfer | D | Both reserves | Ion; Nebula combat | Simulate + reserve score | D |
| enemy_production | Clamp | D | Enemy production | Ion; Nebula combat | Simulate + shutdown score | D |
| production_other | Non-family pair | D | Matching own pair | Ion | Simulate + upgrade heuristic | D |
| swap_resource | Exchange | D | Both differences | String unchanged; Nebula combat | Simulate | G |
| swap_shields | Exchange | D | Both differences | Bool unchanged; Flare/Nebula | Simulate | G |
| sabotage | All production | D | All enemy production | Ion incl. legacy bool; Nebula | Simulate + shutdown score | G |
| random_sabotage | One production | D | All possible, uncertain | Ion; Nebula combat | Conservative immediate check; enumerate 3 targets in tactical score | G |
| random_gain | One reserve | D | All possible, uncertain | Ion | Omit simulation; top-level expected-value score | G |
| random_gain_other | Non-family | D | Non-family, uncertain | Ion | Omit simulation; top-level expected-value score | G |
| random_gain_range_other | Non-family range | D | Non-family, uncertain | Ion bounds | Omit simulation; top-level expected-value score | D |
| conditional | Selected recursive branch | Recursive | Ordered predicate; both branches uncertain after randomness | Recursive Ion/classification | Recursive simulation | Recursive |

Ion recursively scales numeric effect fields, flooring each, except `pierce`,
`shield_collapse_below`, `threshold`, `chance`. Signed values floor too. Costs do not scale.
Solar Flare temporarily zeros both Shields, strips top-level restoration/swap, then
restores reserved values; do not generalize it to a new recursive engine.
Nebula classification uses its existing offensive-key list plus recursive conditions;
misses still pay, retaining explicit top-level direct self_damage and hull_sacrifice. A modifier play
retains its existing RNG draw even when a particular effect needs no random outcome.
Asteroids are independent third-party attacks; Temporal Rift changes draws, not effects.

CardPreferences intentionally classifies only its existing soft-draw subsets recursively;
unknown strategic value is not an execution error. play_again is handled outside the
effect vocabulary in execution, descriptions/inspection and AI extra-action scoring.

## Known limitations, not changes in this pass

- Tactical targets are categories, not a numerical forecast. Mixed exchanges/damage and
  random precursors need not mirror exact final deltas; uncertainty is intentional.
- AI simulation omits modifier context, ignores random gains and assumes collapse harm.
  Its random-gain expectation heuristic is top-level; no new policy is added for nested gains.
- Ion's recursive scaling also scales numeric range bounds/production adjustments, but
  excludes predicate thresholds. This is existing behavior, not a new uniform formula.
- Unusual signed drain/theft/damage values remain structurally accepted because runtime
  accepts them; they are not a recommendation for new card design. No such balance change
  was made. The validator cannot prove an authored description string matches execution.
- Base description strings can intentionally summarize more tersely than derived upgrade
  text. Wording and ordering are preserved; no confirmed gameplay correctness fix is
  bundled into this pass.

## Authoring and extension workflow

Edit existing CardData Resources in the Inspector: **Effects**, **Upgrade Effects**,
**Max Upgrades**, **Family**, **Cost**, **Tier**, **Allocation Category**, **Play Again**.
Register a new identity only in CardLibrary. Validate from the repository root:

```sh
godot --headless --path . --script tools/validate_cards.gd
godot --headless --path . --script tests/card_effect_contract_test.gd
godot --headless --path . --script tests/card_effect_parity_test.gd
python tools/run_regressions.py --godot godot --timeout 360 --results test-results
```

Diagnostics include resource path, title, base/Upgrade I/II, nested field, expected form,
actual type and actual value; CLI exits 1 for invalid data. No Inspector plugin, runtime
validation loop, additional service or engine dependency is required. The shared runner
already discovers the new tests, so CI needs no separate framework.

For a future effect: add a form and nested checks; review all six COVERAGE decisions;
implement execution without changing existing order/RNG; update descriptions, targets,
modifier treatment, AI treatment and inspection as appropriate; add a valid executable
sample with a target assertion and malformed cases. Review CardPreferences separately.
Use explicit no-op/uncertainty decisions where special behavior is unnecessary. Capture
any NEW parity fixture from the pre-change source; never replace existing expected hashes
to make a divergent implementation pass. Ownership and save codecs need no change.

## Verification and size

Stage A completed on unchanged runtime source: editor import passed; 91 of 92 headless
scripts passed initially. `expedition_fresh_process_test` failed its existing final
menu-button assertion and passed an isolated unchanged rerun (3.83 seconds). No fixture
or assertion was changed. All 92 scripts therefore have passing baseline executions,
with that initial intermittent failure retained in the report.

The new `card_effect_baseline.json` was captured before any runtime edits: 2,220 hashes
cover 74 identities × 3 levels × 2 seeds × 5 modifier modes (normal, Ion half, Ion double,
Solar Flare, Nebula). Each record includes direct CombatExecution results/extra action,
modifier results/damage reports/RNG, simulated states, AI decision/RNG, tactical targets,
description and upgrade-comparison text. Every card is affordable in these fixtures.
Read-only analysis is checked against the original states, definition and combat RNG.
Existing expected combat/deck fixtures remain untouched.

Final shared runner: **94 headless regression scripts + editor import passed**, zero
failed suites. This includes card progression/expansion/targets/inspection, AI, modifiers,
combat execution/traces, ownership/determinism, save/resume, map/lifecycle, rewards and
mandatory upgrades. The final positive compare_attribute/fraction_of edge case was added
after the shared run had reached the contract test; the final editor import and both
new suites were rerun through the same runner afterward (1,011 contract checks and
2,220 parity checkpoints, all passing). Existing assertions and expected fixtures were
not weakened or regenerated.

### Files and size

Added: `scripts/cards/card_effect_contract.gd`, `tools/validate_cards.gd`,
`tests/card_effect_contract_test.gd`, `tests/card_effect_parity_test.gd` and their UIDs;
`tests/card_effect_baseline.json`; this document.

Modified: `scripts/combat/ship_combat_state.gd` adds the shared attribute constant;
`scripts/cards/card_targets.gd` consumes it. `card_data.gd`, `card_effects.gd`,
`card_library.gd`, `card_preferences.gd`, `scripts/combat_modifier.gd`,
`scripts/enemy_ai.gd`, `scripts/ui/card_effect_text.gd` receive extension comments.
Documentation updates: `DEVELOPER_GUIDE.md`, `code_health_assessment.md`,
`tactical_preview.md`. No files removed; no existing tests or expected fixtures modified.

| Code scope (lines including comments/blanks) | Before | After |
| --- | ---: | ---: |
| Nine existing touched runtime scripts | 1,274 | 1,283 |
| New development-only contract | 0 | 186 |
| Runtime-folder subtotal | 1,274 | 1,469 |
| New CLI | 0 | 9 |
| Two new test scripts | 0 | 226 |
| Combined affected code | 1,274 | 1,704 |

The 430 added code lines establish validation and tests, not a runtime engine.
JSON fixtures, UIDs and prose are excluded from code totals. Existing executable
function statements in the nine touched runtime scripts are unchanged; only comments
and an identical ordered attribute constant differ. The original 74 card Resources,
prior deck/controller owners, save codec, CombatExecution, TacticalPreview and existing
combat/deck fixtures remain byte-identical. The tracked eager preload/ext_resource
graph grows from 364 to 368 files with zero cycles before/after. Lazy runtime loads and
node ownership are not inferred from that graph.

Structurally invalid CardData that cannot be loaded at all still receives Godot's import
error; precise contract diagnostics apply after loading syntactically valid Resources.
There is no custom parser for broken `.tres` syntax and no claim that validation proves
arbitrary authored prose or future effect combinations correct.

### Newly verified checks (2026-10-24)

- Library CLI: 74 identities, 148 upgrade dictionaries checked, zero errors.
- Focused contract: 1,011 checks, zero failures; 38 deliberately malformed fixtures.
  Includes every-key consumer examples, defaults, legacy bool sabotage, deep branches,
  cycle rejection, duplicate identity, disabled authored upgrades and nested diagnostics.
  The final positive edge case preserves compare_attribute precedence over unused
  fraction_of metadata, without requiring an unused threshold.
- New parity: 2,220 exact pre-change checkpoints match, including direct execution,
  extra actions, all authored upgrade effects, modifiers, AI, descriptions and targets.
- Existing combat parity: 72 unchanged baseline traces match; existing expedition parity:
  1,044 unchanged checkpoints match; deck ownership: 43 checks pass. These are newly
  rerun results, not figures borrowed from the previous refactors.
- Rendered Mobile/Vulkan on llvmpipe: CardInspection 951 checks and TacticalPreview
  42 checks pass at 1280×720 and 960×540. This is desktop software rendering, not a
  physical Android performance measurement. No visual or input tuning changed.
- Ten Python regression-runner unit tests pass; changed documentation links resolve;
  `git diff --check` passes. Both new test scripts exit without ObjectDB warnings;
  existing shutdown warnings elsewhere remain separately reported by the runner.
- No physical Android/Windows device run, APK/export test or new runtime dependency.

## Step 4 numerical forecasting boundary

[CombatForecast](refactoring/combat_forecast.md) is a seventh, rules-facing consumer.
All 27 keys delegate to the existing authoritative resolver; it does not define another
vocabulary. Random outcomes use explicit bounded draw enumeration and conditions resolve
through the same ordered code. Shared modifier execution owns Ion scaling, Flare reserve
handling and the miss transform. CardTargets remains independent category presentation.

New effects must additionally test forecast exactness or explicit incomplete uncertainty;
new random draw APIs require a corresponding deterministic draw-source operation. Existing
FORMS, validation behavior and six-column review ledger are unchanged. AI uses forecasts
only for active-modifier immediate-win and self-damage gates; tactical scoring and recovery
keep their documented legacy approximations. See the linked decision ledger for intentional
selection/RNG differences. Historical Step 3 parity results above describe that stage.

## Symmetric storm family

Ion (Energy, ID 2), Metal (Materials, ID 6) and Psionic (Crew, ID 7) share the same
`_scaled()` implementation and exclusions. All references to Ion numeric scaling in the
consumer matrix now also apply to the matching family of either new storm. No FORMS,
card assets, upgrades, base wording or validation rules change. The Step 4 forecast and
AI relevance check both use the authoritative storm-family context. Legacy four-field
Ion contexts remain accepted. See [storm implementation and tests](storm_family.md).

## Phase 2A persistent effects

`persistent` accepts a single specification per effect dictionary, including in
a selected conditional branch. Define `kind` and `amount`, and supply `stat`
for production or resource schedules. A discount may restrict either `family`
or the primary Power Allocation `category`. Authored charge and cycle limits
are 1–4. Future-action effects accept 0–3 additional own turns through
`turns` (default 1). Ordinary magnitudes are 1–12, penetration is 1–60 percentage points,
and a Hull repair block is one restoration. `retaliation` is a separate
immediate damage addition with a positive cap of 1–12.

`CombatExecution` and `CardEffects` still resolve live actions, simulations
and forecast replays on detached ship snapshots. `ShipCombatState` owns the
active ledger and bounded history. A record stores its mechanical slot, source
card ID and label, whether the source is the holder or its opponent, magnitude,
remaining charges or turn ends, qualifiers and whether it has fired. The ship
whose ledger contains the record is the affected ship. Construction of a new
battle and completion of an existing battle clear both ledgers. Standard expedition
saves still restart unfinished battles from the existing entry checkpoint.
The prototype action path retains its existing settled-turn checkpoint and
validates the bounded effect and history records it already snapshots.

### Action and turn order

1. A battle turn begins after existing round effects and pre-income checks.
   Each installed production system grants its current income adjusted by
   scheduled boosts and jams, with a minimum of zero. Temporary income
   changes leave installed ratings and Systems Failure thresholds intact.
2. Scheduled resource grants, Shield restoration, then deployed weapons
   resolve in that order. Each spends one activation. A lethal tick uses the
   normal battle outcome before either combatant can select another action.
   A completely skipped turn expires turn-end statuses but does not run income
   or scheduled activations.
3. Before a card play, compute the payable cost and check reserves and any
   Shield or Hull sacrifice. Pay once and consume a matching discount only if
   it reduced the price. Printed positive *Play Again* cards still cost at least
   one. Discards grant the existing floor of printed price divided by three
   and consume no play-only charges.
4. Resolve existing operations, followed by any reached conditional branches.
   Attack modifiers affect the first positive damage operation once per card.
   A fully piercing hit leaves bonus penetration available. Add penetration
   as percentage points up to 100%, after the card's own piercing value. Add
   the flat damage bonus after the card's ordinary damage modifiers.
   Apply Hull mitigation only after Shield absorption, once on the first Hull
   hit. The production guard uses one budget across all reductions from the
   first qualifying card. Shield boosts and suppression add together on the
   first restoration and clamp at zero. A Hull block applies to all restoration
   operations from the first qualifying card. Sacrifice and self-damage pay
   their full values.
5. Apply new statuses after the action, so a card cannot benefit from its own
   grant. Buffs for a future action are available immediately, including
   during *Play Again*, and expire at the end of the holder's next own turn.
   Defensive guards expire at the end of the next opponent turn. Recovery
   restrictions expire at the end of the affected opponent's next turn.
   *Play Again* continues the current turn. It never advances income,
   countdowns, or recent-turn history.

One status occupies a mechanical slot. Production modifiers use one slot per
operation and production system. A stronger reapplication replaces the
previous one. An equal application with at least as many remaining activations
refreshes it, except that an equally strong discount with different
qualifiers leaves the existing one in place. Weaker copies leave the current
state alone. Separate effects can coexist and resolve in action order.

Matching storms scale the original immediate card values. Persistent
magnitudes, duration, charges, costs and the retaliation cap stay fixed. A
Nebula miss prevents a hostile application from that card. Already deployed
weapons do not roll for Nebula again. Solar flares suppress Shield recovery,
including scheduled recovery, and temporarily exclude stored Shields from
scheduled damage absorption. Third-party events, the enemy's telegraphed beam
and EMP use their established paths. No guard absorbs those effects. A scheduled
Hull hit uses the normal Hull damage report, including charge disruption where
applicable.

History records the opponent's card and scheduled attacks for the current
and previous opposing turns. It distinguishes raw damage, Shield absorption,
actual Hull damage and prevention. Retaliation uses only that previous actual
Hull loss. Asteroids, self-damage, sacrifices and independent support fire do
not add to it. Recording is enabled when a battle's card pool uses this history.

Printed costs remain on the card definition. The hand shows the payable value
with a down arrow when a discount applies, and inspection shows both. Tactical
target highlights use the shared forecast when an active effect changes the
action. Both drawers show public active effects. Trap identities have a separate visibility boundary.

## Trap resolution

Each ship owns at most one battle-local `armed_trap` record. It contains the base identity, frozen upgrade, original hand index, arming round and authored reaction. The original card stays in the six-card hand and counts toward duplicate limits. Arming pays the effective price, consumes a qualifying discount and ends the turn. Arming a second trap is illegal. Tap an owned armed card to inspect it. **Disarm Trap** spends a turn and replaces the card without a refund. An unarmed trap still discards normally.

| Boundary | Resolution |
|---|---|
| Enemy pays | Validate first. An unaffordable or illegal action cannot trigger a trap. Weather determines which hostile effects land. Storms leave trap values unchanged. |
| Before the first qualifying damage packet | Threat Response restores Shields before damage. Solar flare suppresses this reaction and leaves it armed. Restoration modifiers apply. |
| Damage reaches Hull | Apply piercing, Shield absorption and existing Hull protection first. Reactive Plating spends its remaining budget across actual incoming Hull hits of that card, including a conditional second hit. |
| During economic effects | Double Agent negates theft throughout the card and takes available Crew once. Counterintelligence spends one budget across direct production reductions and resource drains in ordinary resolver order. Transfers, swaps and temporary production jams retain their own rules. |
| After a successful card | Use actual absorbed damage, Hull loss, broken Shields or the landed card's Defense allocation as specified on the trap. Shield clearing can break a field. A swap or a self-sacrifice alone does not count as absorbed damage. |
| After an ordinary discard | Apply the usual discard refund, then resolve the opponent's discard trap. Equal lowest reserves use Materials, Energy, Crew order. Disarming never counts as a discard. |

Aggressive traps add a bounded `strike` to the existing trap definition. Contingency Reserve and Salvage Crew also react to a landed Systems card that explicitly grants a resource or raises production. Supply excludes hand commands and passive income. Shield restoration and prevention keep their original trigger points. The returning attack executes once after the incoming effects and before the next action or outcome. Pursuit Fire strips Shields before its damage packet. Retaliation Salvo bypasses Shields with half its damage. Shield Reflection doubles actual absorbed damage within its authored minimum and maximum. Production-reducing reactions use the ordinary production-loss rules and respect existing protection and the zero floor.

The reaction report includes actual Hull damage, Shield losses, any forced Shield removal, the production system affected, and secondary recovery or protection. Ordinary damage and outgoing reaction damage have separate provenance. A previously saved armed trap is validated against its original identity, level and amount, then restored at the same slot and level with the current effects. Resources already paid and draw state are preserved.

See [Aggressive trap rebalance](trap_rebalance.md) for all twelve definitions and the paired simulation results.
| Outcome and refill | Retaliation is part of the same exchange, even on a lethal hit. Both ships at zero Hull produce the existing draw. Protection can avert a defeat. A surviving battle refills the reacting slot immediately. The acting card retains its own Play Again or normal turn transition. |

Only qualifying opposing card effects and ordinary discards dispatch these hooks. Income, deployed weapons, environmental damage, abilities, Resource Overdrive, EMP and other traps cannot start a second reaction. The resolver claims the trap before applying its effect. Rendering, interrupted animation and input refreshes cannot repeat a claim or draw.

Forecasts and AI evaluate a public snapshot of the opponent. Its only trap field is an unknown-trap flag. Forecast values describe the card alone and lose their guarantees when that flag is present. A reaction's face, name and upgrade first become public upon activation.

An ordinary expedition continues to restart an unfinished battle from its entry checkpoint. The existing prototype settled-turn checkpoint validates the occupied hand identity, level, slot and exact authored effect before restoring it. Battle results, retreat and scene replacement release the battle-local record. Deck ownership and earned upgrades persist independently.

## Tactical commands

`hand_tactic` is a top-level command. The battle adapter supplies the acting hand and the opposing hand to CombatExecution. The same action boundary serves live battles and the paired study. The hand owns the revealed slot, a temporary jam, the next refill filter and the once-per-turn tactical Play Again marker.

| Boundary | Resolution |
|---|---|
| Before commitment | A chosen replacement requires an eligible different slot. Cancel, stale selection and illegal play have no payment or RNG cost. The acting slot, empty slots and armed traps are ineligible. A jammed slot can be discarded or replaced. |
| Pay | Apply one tax surcharge to printed cost, then subtract a qualifying discount. Cost bottoms out at zero, or one for a Play Again card with a positive printed cost. A successful play or arming consumes the tax and any discount that reduced the amount paid. An ordinary discard or disarm consumes neither. |
| Exchange | Resolve immediate effects and trap reactions normally. A lethal exchange ends before hand effects. After a surviving exchange, additional replacements, scans and disruption resolve before playing again or yielding the turn. |
| Seek and replacement | Seek filters the acting slot’s normal refill by family, allocation category or direct Hull repair. It uses the normal rarity roll and falls back to the full pool on the same roll. Forced replacements exclude the outgoing identity. They leave the original card in place if the rolled tier and Tier I fallback have no eligible card. Both preserve all ordinary eligibility and draw weighting. Forced replacement skips discard refunds, discard history and discard traps. |
| Scan | Reveal one non-armed enemy slot in the enemy drawer. The next scan prefers another eligible slot. The revealed detail is private to the observer and expires when the card leaves, changes upgrade, arms as a trap or its owner finishes two turns. |
| Interference | A jam or forced enemy replacement prioritizes the current scan. Without a scan, one eligible slot is chosen randomly. Blind disruption reveals no enemy card. Jam expires after the victim finishes one turn and cannot lock a second slot while active. Tax expires at the same boundary if unused. |
| Play Again | No extra income or timer decrement. Only one hand command can grant Play Again per actor turn. Existing Play Again cards retain their own rules. |

Ion Storms can scale a card’s ordinary numerical effects. They leave search filters, scan duration, tax magnitude and jam duration fixed. Nebula misses cancel hostile jam, forced replacement and tax cards under the existing hostile-effect rules. Search and scan survive Nebula interference on cards with no hostile component. Solar Flares prevent Shield-paid searches. Temporal Rifts affect seek and forced replacement through the normal Tier II draw multiplier.

Forecasts resolve detached ship snapshots and flag unknown hand outcomes. AI scoring uses its own hand and a single scanned enemy card when available. It cannot inspect unrevealed enemy choices or future random draws. Ordinary expedition saves keep the battle entry checkpoint. Settled-turn checkpoints validate that saved scans and jams refer to nonempty, non-armed slots and restore them against the committed hand. Legacy checkpoints can omit the hand records.

Only new expeditions use the Phase 2B starter and reward pools. Existing expeditions preserve the exact previous card order and reward eligibility. The 14 new cards are Tier I and use the existing two-upgrade definitions.
