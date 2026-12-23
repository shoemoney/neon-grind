class_name Mocap
extends RefCounted
## Retargeted CMU motion capture (assets/mocap/, built by tools/mocap.py).
## A missing clip is never an error: clip() returns null and the caller keeps its procedural pose.
##
## Skate clips keep -Z as the direction of TRAVEL, so the body stands sideways on the board.
## Every other clip keeps -Z as the way the actor faces.

const DIR := "res://assets/mocap/"
## Order of the quaternions MocapClip.sample() fills. NOT the order of Humanoid.BONES: map by name.
const BONES: PackedStringArray = [
	"hips", "spine", "chest", "neck", "head",
	"upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R",
	"thigh.L", "shin.L", "foot.L", "thigh.R", "shin.R", "foot.R",
]

static var _index: Dictionary = {}
static var _clips: Dictionary = {}
static var _loaded := false


static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var text := FileAccess.get_file_as_string(DIR + "index.json")
	if text.is_empty():
		push_warning("Mocap: no index")
		return
	var data: Variant = JSON.parse_string(text)
	if data is Dictionary:
		_index = data


static func ids() -> PackedStringArray:
	_ensure()
	return PackedStringArray(_index.keys())


static func has(id: String) -> bool:
	_ensure()
	return _index.has(id.trim_suffix("_m"))


static func clip(id: String) -> MocapClip:
	var found: MocapClip = _clips.get(id)
	if found != null:
		return found
	_ensure()
	if id.ends_with("_m"):
		var source := clip(id.trim_suffix("_m"))
		if source == null:
			return null
		found = source.mirrored()
	else:
		if not _index.has(id):
			return null
		var path := DIR + id + ".res"
		if not ResourceLoader.exists(path):
			return null
		found = MocapClip.new()
		found.setup(id, _index[id], load(path).get_meta("data"))
	_clips[id] = found
	return found


## Left/right mirrored variant of a clip (id + "_m").
static func mirror(id: String) -> MocapClip:
	return clip(id if id.ends_with("_m") else id + "_m")
