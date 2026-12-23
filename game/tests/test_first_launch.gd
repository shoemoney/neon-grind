extends SceneTree
## Who may read models on helper threads (core/preload.gd says why that once hung a first launch). That a first launch really ends is proved with packages and an empty cache, see jury/live.md.

const HELPERS := "threading/worker_pool/max_threads"
var fails := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL ", what)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var files: GDScript = load("res://core/preload.gd")
	var dog: GDScript = load("res://core/watchdog.gd")
	var book: GDScript = load("res://core/swatches.gd")
	var was: Variant = ProjectSettings.get_setting(HELPERS, -1)
	ProjectSettings.set_setting(HELPERS, -1)
	check(files.helpers() == OS.get_processor_count(), "without a setting: one helper for each thread of the processor")
	for n: int in [1, 4, 6, 8, 12, 16]:
		ProjectSettings.set_setting(HELPERS, n)
		check(files.helpers() == n and not files.safe(), "%d helpers never read models" % n)
	ProjectSettings.set_setting(HELPERS, 32)
	check(files.safe() == not book.first_launch(), "32 helpers do, unless the shaders are still to be built")
	ProjectSettings.set_setting(HELPERS, was)
	check(not dog.wanted(self), "no watchdog in tests")
	print("test_first_launch: ", "OK" if fails == 0 else "%d failure(s)" % fails)
	quit(1 if fails else 0)
