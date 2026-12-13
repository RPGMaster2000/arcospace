# Tactical HUD readability and common hand plane

The production tactical profile uses white extra-bold Hull text, blue extra-bold Shield text, restrained drop shadows and condition-coloured Hull segments. EMP and player defense share a lower safe-region footprint with a short connector; enemy telemetry retains its existing slots. Lower placement prefers fixed lanes and avoids the card hand, drawers and projected hulls where space allows. Tight layouts may require the existing fallback.

Resting cards use a shared horizontal vanishing point instead of six local ones. The existing canvas projection and inverse hit test use the same hinge; the lower edge remains fixed and the whole top row converges toward its center. Armed trap visuals inherit the same shader. Selection, discard and Reduced Motion retain flat treatment. Compact card title/effect text is centered in its reserved area, the title column avoids the price, and resource-family gradients and edges have stronger saturation and contrast. Existing noncompact card faces retain their previous styling.

Validation: tactical polish regression includes shared hinge and inverse mapping, trap inheritance, centered description and defense colours/EMP adjacency. Native screenshot and touch-device verification remain required; no new viewports or gameplay changes.
