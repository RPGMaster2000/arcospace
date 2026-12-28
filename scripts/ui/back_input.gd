extends Node
## Send platform Back through the same modal-first path as Escape.
var _queued := false


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST or _queued:
		return
	_queued = true
	_dispatch.call_deferred()


func _dispatch() -> void:
	_queued = false
	# A just-opened embedded notice can still lack window focus while
	# Settings owns the pause. Close only that exclusive notice on Back.
	for notice in get_tree().get_nodes_in_group(&"storage_notice"):
		if notice is AcceptDialog and notice.visible:
			notice.hide()
			return
	var window := _focused_window(get_tree().root)
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.pressed = true
	window.push_input(event)
	event = event.duplicate()
	event.pressed = false
	window.push_input(event)


func _focused_window(window: Window) -> Window:
	for child in window.find_children("*", "Window", true, false):
		if child.visible and child.has_focus(): return child
	return window
