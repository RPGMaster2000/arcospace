# Planetary prototype presentation pass

Testing path remains Settings → Developer Testing → Planetary assault prototype. The original deck, AI and combat formulas are unchanged.

Each commander order reveals a stock card face and targeted lane for 1.45 seconds. Attacking cards send a small orbital tracer and wait 0.45 seconds before impact feedback; resolved changes remain visible for 2 seconds. Enemy orders and their last resolved effects remain readable in the HUD; hidden traps retain secrecy until triggered. Resource/production changes, persistent effects, hand tactics and extra actions are reported, with existing catalog sounds.

Autonomous fire is a separate 0.85-second beat, followed by 1.65 seconds for impact numbers and 1.5 seconds for advancement. The first breakthrough gets an additional infiltration announcement. Logistics ticks are separately identified and next-turn income is applied after advancement presentation. The default synchronous model finish_turn behavior remains intact for existing callers. UI input remains locked during presentation. No new assets, complex cinematics or separate troop simulation. Timings deliberately slow for testing; visuals generic, and final rendered legibility/audio need device verification.
