@tool
extends EditorPlugin
## The existing owner ZIPs remain ignored on disk (raw Vorbis is decoded at
## runtime). Normal Godot exports include only exact, approved GDC and soundtrack takes.
## The isolated release pipeline already stages and verifies its own inputs.

class AudioExport extends EditorExportPlugin:
	const CONTRACT := "res://release/contract.json"
	const STAGED_NOTICE := "res://alpha-attribution.txt"
	const STAGE := "res://.arcospace-release-staged"

	func _get_name() -> String:
		return "Arcospace approved audio"

	func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
		if FileAccess.file_exists(STAGE):
			return # Release.cmd already includes exact verified raw files.
		var spec = JSON.parse_string(FileAccess.get_file_as_string(CONTRACT))
		if not spec is Dictionary:
			push_warning("GDC export: missing approval inventory, using stock audio.")
			return
		var rows = spec.get("bundles", {}).get("alpha", {}).get("files", [])
		var slot_regex := RegEx.new()
		slot_regex.compile("^private/(space|ground|ui|starfront)_sfx/[0-9]{2}-[0-9]{3}[.]ogg$")
		var music_regex := RegEx.new()
		music_regex.compile("^private/music_preview/(alkakrab_0[1238]|torone_explore_03|torone_action_0[12]|zhanko_rescue)[.]ogg$")
		var music_count := 0
		var notices: Array[String] = []
		var count := 0
		for row in rows:
			var member: String = row.get("path", "")
			var is_music := music_regex.search(member) != null
			if row.get("status", "") != "approved" or (slot_regex.search(member) == null and not is_music):
				continue
			var path := "res://" + member
			if not FileAccess.file_exists(path):
				continue
			var file := FileAccess.open(path, FileAccess.READ)
			if file == null or file.get_length() < 64 or file.get_length() > (8 * 1024 * 1024 if is_music else 192 * 1024):
				push_warning("GDC export: rejected changed or invalid take " + member)
				continue
			var data := file.get_buffer(file.get_length())
			var digest := HashingContext.new()
			digest.start(HashingContext.HASH_SHA256)
			digest.update(data)
			if (data.slice(0, 4).get_string_from_ascii() != "OggS"
					or digest.finish().hex_encode() != row.get("sha256", "")):
				push_warning("GDC export: rejected changed or invalid take " + member)
				continue
			add_file(path, data, false)
			if is_music:
				music_count += 1
				var notice := str(row.get("license", "")) + "\n" + str(row.get("attribution", ""))
				if notice not in notices: notices.append(notice)
			else:
				count += 1
		if count > 0:
			notices.append("Sound effects: Sonniss GDC bundle. Licensed for synchronized game use; no standalone distribution.\nhttps://sonniss.com/gdc-bundle-license/")
		if not notices.is_empty():
			notices.sort()
			add_file(STAGED_NOTICE, ("\n\n".join(notices) + "\n").to_utf8_buffer(), false)
		print("GDC export: %d approved sound takes included." % count)
		print("Soundtrack export: %d approved music takes included." % music_count)

var _exporter: EditorExportPlugin

func _enter_tree() -> void:
	_exporter = AudioExport.new()
	add_export_plugin(_exporter)

func _exit_tree() -> void:
	remove_export_plugin(_exporter)
