extends RefCounted
## One small triangle of every material the game draws, laid out where no camera looks. The driver then compiles
## them all at once on the other cores while the main thread is still building the city, instead of one by one as
## things first appear. swatches.res is written by tests/bake_swatches.gd; when it is out of date the game only
## loads slower, nothing looks different.

const BOOK := "res://core/swatches.res"
const LoadLog := preload("res://core/load_log.gd")
const SPOT := Vector3(0, -900, 0)
const STAMP := "user://shader_cache/swatches" ## lies with the shader cache, so clearing one clears the other

const BATCH := 3
const COMPILES: Array[int] = [Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]

static var busy := false ## lay_rest() is still at it
static var _total := 1
static var _dropped := false
static var _rest: Array = [] ## [pair index, see-through] still to lay


## A launch with nothing compiled yet: new install, new version, new driver, or a cleared cache.
static func first_launch() -> bool:
	return not FileAccess.file_exists(STAMP) or FileAccess.get_file_as_string(STAMP) != _key()


static func _key() -> String:
	return "%s|%s|%s|%s" % [ProjectSettings.get_setting("application/config/version", ""), FileAccess.get_modified_time(OS.get_executable_path()),
		RenderingServer.get_video_adapter_name(), ",".join(OS.get_video_adapter_driver_info())]


static func done() -> void:
	DirAccess.make_dir_recursive_absolute(STAMP.get_base_dir())
	var f := FileAccess.open(STAMP, FileAccess.WRITE)
	if f:
		f.store_string(_key())


## The ones the city and the hero need, all at once. The rest (fights, police, Voss, anything fading) is for
## lay_rest(). Returns the node that holds them. Keep it: a shader nobody uses is thrown away again.
## With `step` (done, all) they come `each` at a time, one batch a frame, and it is awaited after each: a Mac compiles for one
## to two minutes on its first launch, and draws nothing until everything that is laid is ready.
static func lay_out(parent: Node, step := Callable(), each := BATCH) -> Node3D:
	var stage := Node3D.new()
	stage.name = "Swatches"
	parent.add_child(stage)
	stage.position = SPOT
	if not ResourceLoader.exists(BOOK):
		return stage
	var book := load(BOOK) as Resource
	LoadLog.mark("swatches read")
	await parent.get_tree().process_frame # reading the book takes seconds: a picture before the next such step
	var materials: Array = book.get_meta("materials")
	var meshes: Array = book.get_meta("meshes")
	var pairs: PackedInt32Array = book.get_meta("pairs")
	# the first lamp of this kind makes every material need one more version: have it here from the start
	var lamp := OmniLight3D.new()
	lamp.omni_range = 0.1
	lamp.shadow_enabled = true
	stage.add_child(lamp)
	# the same goes for the first picture taken with this sky: a camera that sees none of it takes two
	var eye := Camera3D.new()
	eye.name = "eye"
	eye.position = Vector3.UP * 200.0
	eye.rotation.x = PI * 0.5
	eye.far = 5.0
	stage.add_child(eye)
	eye.make_current()
	var early := int(book.get_meta("early", pairs.size() / 3))
	_rest.clear()
	var fading: Array = []
	for i in pairs.size() / 3:
		if i < early:
			_lay(stage, materials, meshes, pairs, i, false)
			if step.is_valid() and i % each == each - 1:
				await step.call(i + 1, early)
		else:
			_rest.append([i, false])
		if pairs[i * 3 + 2]:
			fading.append([i, true])
	_rest.append_array(fading) # fights first, then whatever turns see-through
	_total = maxi(1, _rest.size())
	LoadLog.mark("swatches laid")
	return stage


## The game is closing: lay no more, and do not count this launch as finished.
static func drop() -> void:
	_dropped = true
	_rest.clear()


## Shaders in the cache by now.
static func built(dir := "user://shader_cache") -> int:
	var n := 0
	for file in DirAccess.get_files_at(dir):
		n += int(file.ends_with(".cache"))
	for sub in DirAccess.get_directories_at(dir):
		n += built(dir.path_join(sub))
	return n


## How much of the rest is there, 0 to 1.
static func progress() -> float:
	return 1.0 - float(_rest.size()) / _total


## Lays the rest, `each` a frame: that part is the main thread's and belongs behind the bar (progress() says how far).
## Await it; true when all of them are compiled as well, which goes on by itself on the other cores.
static func lay_rest(stage: Node3D, each := 4) -> bool:
	var book := load(BOOK) as Resource if ResourceLoader.exists(BOOK) else null
	busy = true
	while not _rest.is_empty():
		if book == null or not is_instance_valid(stage) or not stage.is_inside_tree():
			_rest.clear() # nobody waits for these any more
			busy = false
			return false
		var next: Array = _rest.pop_front()
		_lay(stage, book.get_meta("materials"), book.get_meta("meshes"), book.get_meta("pairs"), next[0], next[1])
		if _rest.size() % each == 0:
			await stage.get_tree().process_frame
	# the last ones are still on the other cores: done when nothing new has come in for a while
	var last := -1
	var quiet := 0.0
	for i in 200:
		if not is_instance_valid(stage) or not stage.is_inside_tree():
			break
		var n := 0
		for id in COMPILES:
			n += int(Performance.get_monitor(id))
		quiet = quiet + 0.1 if n == last else 0.0
		last = n
		if quiet > 0.55:
			break
		await stage.get_tree().create_timer(0.1, true, false, true).timeout
	busy = false
	return is_instance_valid(stage) and not _dropped


static func _lay(stage: Node3D, materials: Array, meshes: Array, pairs: PackedInt32Array, n: int, fades: bool) -> void:
	var i := n * 3
	var mesh: Mesh = meshes[pairs[i + 1]]
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = materials[pairs[i]]
	mi.position = Vector3(n % 40, 0.0, float(n / 40))
	mi.transparency = 0.5 if fades else 0.0 # asks for the see-through version as well
	if mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_BONES:
		var bones := Skeleton3D.new()
		for b in 80: # as many as the biggest body, or the engine complains about every one
			bones.add_bone("b%d" % b)
		stage.add_child(bones)
		bones.add_child(mi)
		var skin := Skin.new()
		for b in 80:
			skin.add_bind(b, Transform3D())
		mi.skin = skin
		mi.skeleton = NodePath("..")
	else:
		stage.add_child(mi)
