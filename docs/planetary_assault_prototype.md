# Planetary Assault prototype

Launch from **Title → Settings → Developer Testing → Planetary assault prototype** with the selected ship’s starter pool. From an unsaved developer expedition, use **Planetary prototype · exit test run** to bring the equipped pool and upgrades. The mode returns to the title on exit. Direct editor launch uses `scenes/prototypes/planetary_assault.tscn` with Endeavour.

## Conquer two roads

Each road has a forward position, an intermediate fortification and a final objective. The lit position and its stationary defenders share one Health and Armor pool. Select a lane, play or discard a card, or pass. Each commander has one six-card hand, one shared wallet and one income payment per turn. Cards can earn extra actions. After enemy command, all live fronts exchange fire simultaneously.

A checkpoint falls at zero Health. Its defenders go offline, the installation turns into a wreck, and the allied formation drives to the next engagement position if it survives. A checkpoint that falls during a volley still fires its shot from that volley. The replacement can participate starting with the next exchange. A checkpoint captured during command is already replaced when the round’s volley begins.

The third conquest secures its lane. Losing an allied formation loses its lane, including when both sides take lethal damage in the final volley. The installation still counts as neutralized in that case. Two secured lanes win and two lost lanes lose. Outcome evaluation follows the full simultaneous batch, checking victory before defeat as before.

## Cards and effects

The existing card resolver reads the active checkpoint as Hull and Shields. Repair, armor stripping, piercing, disruption and reactive cards use their usual resolution. A checkpoint caps stored Health and Armor after the action, while the allied formation retains the prototype’s normal card stacking. A destroyed checkpoint loses its effects and hit history. Allied formation effects and history travel with it. For example, an allied Automated Turret continues ticking against the lane’s next target. Enemy scheduled effects belong to the checkpoint that issued them. Shared production, cost and supply effects persist across the map.

Traps occupy one hand slot per side and are bound to their lane. They survive a change of checkpoint unless consumed or disarmed, and are cleared when the lane closes. Generic volleys and scheduled damage keep the prototype’s existing trap restrictions. Stock card faces retain space terminology. Hand replacement defaults to the first eligible slot. Played and discarded cards refill at the outgoing turn boundary; empty slots from unsuccessful draws are retried at later outgoing boundaries without relaxing card eligibility. The prototype uses formation and checkpoint Health for outcomes and omits the standard space battle’s encounter modifiers, Systems Failure, Overdrive, and campaign skill passives.

## Tuning and presentation

`scripts/prototypes/planetary_checkpoints.gd` holds the nine designations, Health, starting Armor, Armor ceilings and defensive firepower. Starting Health plus Armor totals 47–50 per road versus 44 for the former mobile formation. Forward positions start at 10–11 combined durability, intermediate positions at 16–17, and final objectives at 21–22. Base defensive firepower grows from 3 to 5. Generic fire keeps Health scaling and ±15% variation. Enemy command ranks live fronts by breach risk and allied vulnerability before asking the existing card AI for a play.

The battlefield uses three arc-length-sampled roads and fixed engagement gaps. Drag pans, pinch or wheel zooms, and two-finger twist and vertical drag rotate and tilt. Desktop right-drag rotates and tilts. The full-screen view keeps the compact hand, resource readouts, physical trap cards and one instrument per allied formation and active checkpoint. The hand retracts during ground combat. Each front’s presentation begins two seconds after the previous live front, applying values already committed by one model exchange.

Run the focused suite with `godot --headless --path . --script res://tests/planetary_prototype_test.gd`. The recurring headless suite discovers it automatically.
