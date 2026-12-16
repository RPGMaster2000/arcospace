extends RefCounted
## Pure two-finger gesture arbitration shared by tactical overview cameras.
enum Mode { NONE, PINCH, TWIST, TILT }
const TWIST_THRESHOLD := 8.0
const PINCH_THRESHOLD := 0.10
const TILT_THRESHOLD := 18.0
const TILT_SENSITIVITY := 0.22

static func classify(first_delta: Vector2, second_delta: Vector2, ratio: float, twist: float) -> int:
	var midpoint := (first_delta + second_delta) * 0.5
	var pinch_score := absf(log(maxf(0.001, ratio))) / PINCH_THRESHOLD
	var twist_score := absf(twist) / TWIST_THRESHOLD
	var parallel_vertical := first_delta.y * second_delta.y > 0.0 and minf(absf(first_delta.y), absf(second_delta.y)) >= 8.0 and absf(midpoint.y) > absf(midpoint.x) * 1.4
	var tilt_score := absf(midpoint.y) / TILT_THRESHOLD if parallel_vertical else 0.0
	if maxf(pinch_score,maxf(twist_score,tilt_score)) < 1.0: return Mode.NONE
	if tilt_score >= pinch_score and tilt_score >= twist_score: return Mode.TILT
	if twist_score >= pinch_score: return Mode.TWIST
	return Mode.PINCH
