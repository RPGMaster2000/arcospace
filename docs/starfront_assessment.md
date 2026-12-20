# Starfront contact assessment

PR 6A starts from `c2dbd0f1`, the merge of PR #294. The assessment opens after Starfront's swept-contact logic commits the encounter and stops travel. The live contact records whether the contacted enemy was the chosen destination. Reopening or resuming a committed contact shows **Contact locked** when the original travel intent is unavailable.

The assessment leads with the enemy, faction, immediate threat, paused clock and required action. **Enemy Intel** expands the existing briefing below the fixed **Enter Combat** button. Committed contacts follow the existing combat handoff. The guided briefing highlights the visible summary before handing focus to the combat action.

The existing Starfront camera frames the actual ships in the pane beside the controls. The view settles immediately, with a subdued treatment of the current sky and a warm local light against the existing cool fill. The tactical snapshot restores the sky and disposes of the assessment light. No new scene, ship, texture or external dependency is used.

## Native captures

Godot 4.7.2, GL Compatibility on Mesa llvmpipe. Both screenshots use the production Starfront scene and seed 1042. The test starts the navigation leg near the Marauder to repeat the encounter reliably.

- [800 × 450, selected contact](starfront_assessment/contact-compact.webp)
- [1536 × 717, intercepted in transit](starfront_assessment/contact-wide.webp)

## Verification

The contact test exercises actual navigation and swept contact for a targeted interception and a free-travel interception. It checks ship placement, contact origin, a frozen strategic clock, opening Intel without moving the combat action, reopening a locked contact and entering battle with the first touchscreen event. The compact fixture uses Standard motion. The wider fixture uses Reduced Motion with Skip Cinematics enabled.

## OnePlus playtest

- Set a course for a Marauder, then try a separate route that brings an enemy across your path. Check that the summary describes how each contact happened and the paused countdown makes sense.
- Open and scroll Enemy Intel. Confirm Enter Combat stays accessible and a single tap starts the battle. Try Android Back during a locked contact.
- Repeat with Reduced Motion and Skip Cinematics individually. Check text size, touch targets, warm and cool ship lighting in a brighter system, and any visible hitch between map and assessment.
