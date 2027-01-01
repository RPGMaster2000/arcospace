extends RefCounted
## Installed soundtrack. The separately licensed boss take remains developer-only.
const ROOTS := ["res://private/music_preview/", "user://music_preview/"]
const MAX_BYTES := 8 * 1024 * 1024
const POOLS := {
	"title": ["alkakrab_01"],
	"starsystem": ["alkakrab_02", "alkakrab_03", "alkakrab_08", "torone_explore_03"],
	"space": ["torone_action_01", "torone_action_02"],
	"ground": ["zhanko_rescue"],
	"mothership": ["torone_boss"],
}
var last_take: Dictionary = {}
var roots := ROOTS
var allow_owner_boss := false


# Sequential rotation avoids immediate repeats and never consumes gameplay RNG.
# No cache of private music; only the two actual voices retain streams.
func next_take(context: String) -> Dictionary:
	var pool: Array = POOLS.get(context, [])
	if context == "mothership":
		pool = POOLS.mothership + POOLS.space if allow_owner_boss else POOLS.space
	if pool.is_empty(): return {}
	var previous := pool.find(last_take.get(context, ""))
	if context == "mothership" and allow_owner_boss: previous = -1
	for offset in range(1, pool.size() + 1):
		var id: String = pool[(previous + offset) % pool.size()]
		for root in roots:
			var path: String = root + id + ".ogg"
			if not FileAccess.file_exists(path): continue
			var file := FileAccess.open(path, FileAccess.READ)
			if file == null or file.get_length() > MAX_BYTES: continue
			var bytes := file.get_buffer(file.get_length())
			if bytes.size() < 64 or bytes.slice(0, 4).get_string_from_ascii() != "OggS": continue
			var stream := AudioStreamOggVorbis.load_from_buffer(bytes)
			if stream == null or stream.get_length() < 1.0 or stream.get_length() > 600.0: continue
			# The full Rescue Mission score has a natural ending, not an authored loop.
			# Map/space pools advance at track boundaries instead of single-track loops.
			stream.loop = context == "title" or context == "mothership"
			last_take[context] = id
			return {"id": id, "stream": stream}
	return {}
