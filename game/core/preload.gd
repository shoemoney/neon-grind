extends RefCounted
## Files the last part of loading needs, asked for once the first sky is drawn (core/prime.gd): the engine reads them on its own threads while
## the city is being built. Whoever load()s one later gets it at once.

const MODELS: PackedStringArray = ["hero", "boss", "drone", "enforcer", "thug", "brawler", "gunner", "brute", "rider", "ped", "ped2", "ped3", "ped4", "throne", "arena_props", "cars/car_cop", "cars/car_lux", "cars/drone"]
const MANY := 20 ## helpers
const Swatches := preload("res://core/swatches.gd")
const SONGS: PackedStringArray = ["boss_bed", "boss_bass", "boss_drums", "chase_bed", "chase_bass", "chase_drums"]

static var _work: Thread
static var _asked: PackedStringArray = []


## Clips and outfits on a thread while the main one builds the city. OFF unless NG_THREADS=1, and to stay off: outfits
## make materials and meshes, the city does so at the same time, and that corrupts memory (see City.build). Without it
## Main._warm_up() makes them, on the main thread. Call settle() before the first body is made.
static func start_work() -> void:
	if _work != null or OS.get_environment("NG_THREADS") != "1" or DisplayServer.get_name() == "headless":
		return
	_work = Thread.new()
	if _work.start(_do_work) != OK:
		_work = null


static func settle() -> void:
	if _work != null:
		_work.wait_to_finish()
		_work = null


static func _do_work() -> void:
	var body := load("res://player/humanoid.gd") as GDScript
	var clips := load("res://player/mocap.gd") as GDScript if ResourceLoader.exists("res://player/mocap.gd") else null
	if body and clips and body.can_instantiate():
		for id: String in clips.call("ids"):
			if not id.begins_with("skate"): # as Crowd.warm_up() has it, which then finds them all done
				for name_: String in ([id] if id.ends_with("_m") else [id, id + "_m"]):
					body.call("_baked", name_)
	Outfit.warm()


## Tried and dropped: asking for the city's pictures and shaders as well. They are read sooner, but the driver takes them
## in on the main thread either way, and that is the time.
static func request() -> void:
	if DisplayServer.get_name() == "headless": # its stand-in renderer is not safe to call from a thread
		return
	if not safe():
		return
	for name_ in MODELS:
		_ask("res://assets/models/%s.glb" % name_)
	for name_: String in Humanoid.STREET: # asking twice is harmless
		_ask("res://assets/models/%s.glb" % name_)
	People.request() # the bought people, 8 MB each: read on the loader's threads
	for name_ in SONGS:
		_ask("res://assets/music/%s.ogg" % name_)


## A model brings its materials. While their shaders are not built yet, the helper thread that reads it sleeps until other
## helpers have built them. With 4 to 12 helpers, one for each thread of the processor, all of them slept at once and a first
## launch hung for good (the engine's own fault, godotengine/godot issue 125817, seen in 4.7.2). Later launches find the
## shaders on the disk; a changed quality can still ask for new ones, so few helpers never get models to read. Then the main
## thread reads them when they are needed.
static func safe() -> bool:
	if OS.get_environment("NG_PRELOAD") == "1": # tests: the old way, to see it hang
		return true
	return helpers() >= MANY and not Swatches.first_launch()


static func helpers() -> int:
	var n := int(ProjectSettings.get_setting("threading/worker_pool/max_threads", -1))
	return n if n > 0 else OS.get_processor_count()


## The same files as paths, for whoever wants them taken in one after the other.
static func for_the_street() -> PackedStringArray:
	var out: PackedStringArray = []
	for name_: String in Array(MODELS) + Array(Humanoid.STREET):
		out.append("res://assets/models/%s.glb" % name_)
	if People.ready():
		for who: String in People.WHO:
			out.append(People.DIR + who + ".scn")
	for name_ in SONGS:
		out.append("res://assets/music/%s.ogg" % name_)
	for path in ["res://intro/voss.gd"]:
		out.append(path)
	return PackedStringArray(Array(out).filter(func(path: String) -> bool: return ResourceLoader.exists(path)))


static func _ask(path: String) -> void:
	if ResourceLoader.exists(path) and not ResourceLoader.has_cached(path) and ResourceLoader.load_threaded_request(path) == OK:
		_asked.append(path)


## Only when the game ends: until then the open request keeps the file in memory for whoever load()s it. One that nobody
## fetches stays behind as an object when the engine closes.
static func drop() -> void:
	for path: String in _asked + People.asked:
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
			ResourceLoader.load_threaded_get(path)
	_asked.clear()
	People.asked.clear()
