# UI typography

The general GUI font is Exo 2 (upright variable font, unmodified); Rajdhani SemiBold is used for Command Center navigation, ship name, diagnostic captions and large reserve/income values. Card faces retain their explicit DejaVu Sans typography. The existing bundled emoji and DejaVu glyph fallbacks remain available. No runtime network downloads or platform font installation are required.

## Upstream files

- Rajdhani SemiBold: https://github.com/google/fonts/tree/main/ofl/rajdhani — original `Rajdhani-SemiBold.ttf`, Git blob `d43750bd05c130d36c8e7fbeb06ecd7c5d3c3b17`. Copyright 2014 Indian Type Foundry. SIL Open Font License 1.1: [OFL-Rajdhani.txt](OFL-Rajdhani.txt).
- Exo 2: https://github.com/google/fonts/tree/main/ofl/exo2 — original `Exo2[wght].ttf`, Git blob `9cb20188a07687580312d2099e6c79ca8ecb7b58`; bundled as `Exo2.ttf` without modifying its bytes or font metadata. Copyright 2013 The Exo 2 Project Authors. SIL Open Font License 1.1: [OFL-Exo2.txt](OFL-Exo2.txt).

The license notices are explicitly included in the Web, Android and Windows export presets. The font experiment changes presentation only. Verify native screenshots at all existing test sizes, including compact Command Center and FTUE layouts, combat forecasts, emoji/symbol rendering and card text. Physical Android testing remains necessary.
