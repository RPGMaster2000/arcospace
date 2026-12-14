# Starfront command dock

Follow-up to the approved ultrawide concept. Replace detached ship/economy groups with a single narrow bottom row.

- Identity and faction remain upper-left; selecting the identity opens the existing system report, replacing the globe.
- Objective, pressure and turret count remain upper-right. Eligible FTL remains contextual, centered and overview-only.
- The same horizontal order is retained at every landscape width: Hull with its only segmented ship meter, Shields, EMP, Materials/Energy/Crew, gold Salvage, Reference/settings and Command Center. Conditional existing actions such as decoy deployment remain supported. There is no separate desktop arrangement or wrapping layout.
- All dock/header panels share a common scale. Desktop starts at 0.88; Android at 1.0; available width limits the common scale when necessary. Extra horizontal space is allocated to group spacing, not larger font sizes. Extremely narrow logical viewports necessarily reduce physical input footprints; device validation remains required.
- The resource trio retains its family glyphs, actual starting reserve, modifiers and per-turn income. First activation briefly reveals the relevant colored resource/production name. A second activation while the caption is visible opens the existing full read-only report. Reduced interface motion removes the fade.
- EMP shows the ship's actual charge requirement with the resolved starting bonus, or OFF with offline turns. No invented Shield or EMP percentage bars.
- Command Center uses the original action with permanent inline SP and card-upgrade counts. Zero is muted; positive points are green and card upgrades gold. Both values are read from the existing skills state. The upgrade glyph is procedural.
- Optional PoI/station focus retains the same dock and header without remounting resource controls. Reserve the dock and top headers when fitting the station content. The existing guarded exit button becomes a red close tab above the scroll region. Required encounter previews and outcome selection retain their existing layouts and safety guards.
- Starfront's zoom buttons are hidden, retaining existing pinch and wheel input. Exploration and Warzone retain their previous HUD/zoom controls.

Tests: update existing Starfront layout and report fixtures, including real mouse/touch report opening, contextual resource label, progression counters, persistent focus and red close. Actual native screenshots and Android calibration remain pending.
