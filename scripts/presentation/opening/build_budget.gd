extends RefCounted
## One covered build, on the main thread. The ticket expires with its owner.
## Never retain a scene from a loader callback or send a Node to the worker.
const SLICE_USEC := 6000
var _tree: SceneTree
var _owner: WeakRef
var _deadline: int
var _ticket: int
const MAX_REQUESTS := 2
var _waiting: Array[String] = []
var _pending: Array[String] = []
var _assets: Array[Resource] = []
var _task := -1
static var _busy := false

func _init(owner: Node) -> void:
	_tree = owner.get_tree()
	_owner = weakref(owner)
	_ticket = int(owner.get_meta(&"build_ticket", 0)) + 1
	owner.set_meta(&"build_ticket", _ticket)
	_deadline = Time.get_ticks_usec() + SLICE_USEC

func current() -> bool:
	var owner: Node = _owner.get_ref()
	return is_instance_valid(owner) and owner.is_inside_tree() and not owner.is_queued_for_deletion() \
		and owner.get_meta(&"build_ticket", 0) == _ticket

func step() -> bool:
	if Time.get_ticks_usec() >= _deadline:
		await _tree.process_frame
		_deadline = Time.get_ticks_usec() + SLICE_USEC
	return current()

# Own one short list of biome-specific paths. Always consume completed
# requests, even if a navigation change has already retired their recipient.
func prefetch(paths: Array) -> void:
	if OS.has_feature("web"): return
	for path: String in paths:
		if path in _pending or path in _waiting: continue
		_waiting.append(path)
	_pump()
	if _pending and not _tree.process_frame.is_connected(_drain.bind(self)):
		_tree.process_frame.connect(_drain.bind(self))

func _pump() -> void:
	if not current():
		_waiting.clear()
		return
	while _waiting and _pending.size() < MAX_REQUESTS:
		var path: String = _waiting.pop_front()
		if ResourceLoader.load_threaded_request(path) == OK:
			_pending.append(path)

func _drain(_keep_alive: RefCounted) -> void:
	for i in range(_pending.size() - 1, -1, -1):
		var path := _pending[i]
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
		_pending.remove_at(i)
		if status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE: continue
		var asset := ResourceLoader.load_threaded_get(path)
		if asset != null and current(): _assets.append(asset)
	_pump()
	if _pending.is_empty(): _tree.process_frame.disconnect(_drain.bind(self))

func assets_ready() -> bool:
	while _pending and current():
		await _tree.process_frame
	return current()

# Serialize CPU jobs across cancellations. A detached job runs to completion
# and is reaped even if its scene is freed while waiting. No joining a live
# worker from _exit_tree. The main thread reads results only after the join.
func compute(work: Callable) -> bool:
	if OS.has_feature("web"):
		work.call()
		return await step()
	while _busy and current(): await _tree.process_frame
	if not current(): return false
	_busy = true
	_task = WorkerThreadPool.add_task(work)
	_tree.process_frame.connect(_poll.bind(self))
	while _task >= 0 and current(): await _tree.process_frame
	return current()

func _poll(_keep_alive: RefCounted) -> void:
	if not WorkerThreadPool.is_task_completed(_task): return
	WorkerThreadPool.wait_for_task_completion(_task)
	_tree.process_frame.disconnect(_poll.bind(self))
	_task = -1
	_busy = false
