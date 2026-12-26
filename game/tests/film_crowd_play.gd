extends "res://tests/play.gd"
## The play film's scenes (tests/play.gd), with the audience counted: every second, at which spot there is one, how many
## there are, how many the camera has in the picture taller than 6 % of its height and not behind anything, and how far off.
## SCENES=plaza,mega,cut,row godot --headless --fixed-fps 60 --path . --script res://tests/film_crowd_play.gd
## REC=<file.json> also writes where he and the camera were ten times a second (for placing people).
## Ends with "FILM SEEN <scene> <share of seconds with 3 or more>". Also runs windowed, for pictures and film like play.gd:
## SCRIPT=res://tests/film_crowd_play.gd tools/film.sh out.mp4 plaza,mega,cut 12

const TALL := 0.06
const ENOUGH := 3

var _scn := ""
var _secs := 0
var _good := 0
var _n := 0
var _rec: Array = []
var _lit := 0
var _looked := 0


func _watch(name: String, seconds: float, finish: float = 0.0) -> void:
	_scn = name
	_secs = 0
	_good = 0
	_n = 0
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1920, 1080)
	process_frame.connect(_tally)
	await super._watch(name, seconds, finish)
	process_frame.disconnect(_tally)
	if _looked > 0:
		print("FILM LIT %s %d%% of %d sightings brighter than the floor beside them" % [name, 100 * _lit / _looked, _looked])
		_lit = 0
		_looked = 0
	print("FILM SEEN %s %d%% (%d of %d s)" % [name, 100 * _good / maxi(_secs, 1), _good, _secs])


## The brightest third of a small patch there: a person is lit points on dark cloth, not a flat tone.
func _luma(picture: Image, cam: Camera3D, at: Vector3, frac: float) -> float:
	var scale := Vector2(picture.get_size()) / root.get_visible_rect().size
	var c := Vector2i(cam.unproject_position(at) * scale)
	var half := maxi(2, int(frac * picture.get_height() * 0.12))
	var all: Array[float] = []
	for x in range(-half, half + 1, maxi(1, half / 4)):
		for y in range(-half, half + 1, maxi(1, half / 4)):
			all.append(picture.get_pixel(clampi(c.x + x, 0, picture.get_width() - 1), clampi(c.y + y, 0, picture.get_height() - 1)).get_luminance())
	all.sort()
	var top := all.slice(all.size() * 2 / 3)
	return top.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / top.size()


func _tally() -> void:
	_n += 1
	if OS.has_environment("REC") and _n % 6 == 0:
		var c := root.get_camera_3d()
		var t := c.global_transform
		var p := pos()
		_rec.append({"scene": _scn, "t": _n / 60.0, "p": [p.x, p.y, p.z], "o": [t.origin.x, t.origin.y, t.origin.z], "f": [-t.basis.z.x, -t.basis.z.y, -t.basis.z.z], "fov": c.fov})
		var out := FileAccess.open(OS.get_environment("REC"), FileAccess.WRITE)
		out.store_string(JSON.stringify(_rec))
		out.close()
	if _n % 60 != 30:
		return
	var aud: Node3D = crowd.get("audience")
	var cam := root.get_camera_3d()
	var space := cam.get_world_3d().direct_space_state
	var seen := 0
	var near := 999.0
	var tall := 0.0
	var fans: Array = aud.get("fans")
	var picture: Image = null if DisplayServer.get_name() == "headless" else root.get_texture().get_image()
	for f: Node3D in fans:
		var vis: Node3D = f.get("vis")
		if not is_instance_valid(f) or vis == null or not vis.visible or float(f.get("_fade")) > 0.5:
			continue
		var h := 1.75 * (0.78 if f.get("seated") else 1.0)
		var foot := f.global_position
		var head := foot + Vector3.UP * h
		var mid := foot + Vector3.UP * h * 0.65
		if cam.is_position_behind(mid) or not root.get_visible_rect().has_point(cam.unproject_position(mid)):
			continue
		var frac := absf(cam.unproject_position(head).y - cam.unproject_position(foot).y) / root.get_visible_rect().size.y
		if frac < TALL:
			continue
		var clear := false
		for at: Vector3 in [mid, head - Vector3.UP * 0.1]:
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, at, 1)).is_empty():
				clear = true
		if clear:
			seen += 1
			if picture: # is he brighter than the ground he is seen against
				var side := cam.global_basis.x * 1.1
				_looked += 1
				_lit += int(_luma(picture, cam, mid + Vector3.UP * 0.1, frac) > _luma(picture, cam, foot + side, frac))
			near = minf(near, pos().distance_to(f.global_position))
			tall = maxf(tall, frac)
	var spot: int = aud.get("spot")
	var names: Array = aud.get_script().get_script_constant_map()["SPOTS"]
	var gap := -1.0 if spot < 0 else float(aud.get_script().call("gap", spot, pos()))
	_secs += 1
	_good += int(seen >= ENOUGH)
	print("FILM CROWD %-6s %2d s  spot %-6s fans %2d  seen %2d  tallest %2.0f%%  spot %4.0f m  at %s" % [_scn, _secs, "-" if spot < 0 else str(names[spot][0]), fans.size(), seen, tall * 100.0, gap, str(pos().snappedf(1.0))])
