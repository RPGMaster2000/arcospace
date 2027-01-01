@tool
extends EditorPlugin
## The existing owner ZIPs remain ignored on disk (raw Vorbis is decoded at
## runtime). Normal Godot exports include only exact, approved GDC takes.
## The isolated release pipeline already stages and verifies its own inputs.

class AudioExport extends EditorExportPlugin:
	const CONTRACT := "res://release/contract.json"
	const STAGED_NOTICE := "res://alpha-attribution.txt"
	const STAGE := "res://.arcospace-release-staged"

	func _get_name() -> String:
		return "Arcospace GDC audio"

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
		var count := 0
		for row in rows:
			var member: String = row.get("path", "")
			if row.get("status", "") != "approved" or slot_regex.search(member) == null:
				continue
			var path := "res://" + member
			if not FileAccess.file_exists(path):
				continue
			var file := FileAccess.open(path, FileAccess.READ)
			if file == null or file.get_length() < 64 or file.get_length() > 192 * 1024:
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
			count += 1
		if count > 0:
			add_file(STAGED_NOTICE, ("Sound effects: Sonniss GDC bundle. Licensed for synchronized game use; no standalone distribution.\nhttps://sonniss.com/gdc-bundle-license/\n").to_utf8_buffer(), false)
			print("GDC export: %d approved sound takes included." % count)

var _exporter: EditorExportPlugin

func _enter_tree() -> void:
	_exporter = AudioExport.new()
	add_export_plugin(_exporter)

func _exit_tree() -> void:
	remove_export_plugin(_exporter)
