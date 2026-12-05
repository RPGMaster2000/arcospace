extends RefCounted
## Embedded Command Center surfaces are already inside the outer safe area.
const INSET_X := 14
const INSET_Y := 10
const GAP := 6
const SECTION := 12
const ROW := 5
const FRAME := 8


static func font(metrics: RefCounted, role: String) -> int:
	match role:
		"value": return metrics.font_pixels(26, 19)
		"heading": return metrics.font_pixels(22, 16)
		"navigation": return metrics.font_pixels(18, 14)
		"label": return metrics.font_pixels(16, 12)
		"metadata": return metrics.font_pixels(14, 11)
	return metrics.font_pixels(18, 14)


static func action(metrics: RefCounted) -> float:
	return metrics.action_height(42)
