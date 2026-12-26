extends SceneTree
## Fights of two (ai/duet.gd) between two people on the pavement in the city, one pair after the other, seen from the side.
## SCRIPT=res://tests/film_duet.gd tools/film.sh out.mp4 x 1        SHOTS=dir also saves six moments of every pair.
## STREET=1 instead shows the scenes of ai/crowd.gd: the arrest, then the march.
## The two are actors as the game has them (a node that carries its Humanoid as `vis`), and everything that is done to
## them here is what the game would do: try_start, the contact callback, the result, and getting up again.

## [pair, who does it, to whom, get up afterwards]
const SHOW := [
	["jaw", "brawler", "gunner", true],
	["uppercut", "thug", "brawler", false],
	["boot", "hero", "gunner", false], ## the hero on his feet, his board in his hand
	["combo", "gunner", "thug", false],
	["shoulder", "brawler", "thug", false],
	["slam", "thug", "gunner", true],
	["duck", "gunner", "brawler", false],
	["roundhouse", "hero", "brawler", false],
	["headlock", "thug", "gunner", false],
	["beating", "enforcer", "thug", false], ## a guard with his baton
	["suplex", "brawler", "gunner", false],
]


class Man:
	extends Node3D
	var vis: Humanoid
	var alive := true


var _cam: Camera3D
var _label: Label
var _sound: AudioStreamPlayer
var _frames := 0


func _initialize() -> void:
	_run.call_deferred()


func _man(kind: String, seed_: int, at: Vector3, faces: Vector3) -> Man:
	var m := Man.new()
	root.add_child(m)
	m.position = at
	m.rotation.y = atan2(-faces.x, -faces.z)
	m.vis = Humanoid.create(kind, seed_)
	m.add_child(m.vis)
	return m


## A plank in a hand: the board of a hero on his feet, or the baton of a guard, along his forearm.
func _prop(m: Man, size: Vector3, colour: Color) -> MeshInstance3D:
	var p := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var paint := StandardMaterial3D.new()
	paint.albedo_color = colour
	paint.roughness = 0.6
	box.material = paint
	p.mesh = box
	m.add_child(p)
	return p


func _hold(p: MeshInstance3D, h: Humanoid, side: String, long: float, along_arm: bool) -> void:
	var hand := h.global_transform * h.bone_position("hand." + side)
	var elbow := h.global_transform * h.bone_position("forearm." + side)
	var way := (hand - elbow).normalized()
	if not along_arm: # a board hangs from the fist, nose down and ahead
		way = (Vector3.DOWN * 2.0 - h.global_basis.z).normalized()
	var side_ := way.cross(h.global_basis.x).normalized()
	p.global_transform = Transform3D(Basis(way.cross(side_).normalized(), side_, way), hand + way * long * (0.45 if along_arm else 0.3))


func _ground(at: Vector3) -> float:
	var space := root.world_3d.direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 4.0, 1))
	return (hit.position as Vector3).y if not hit.is_empty() else at.y


func _frame() -> void:
	await process_frame
	_frames += 1


func _run() -> void:
	var city: Node3D = (load("res://world/city.gd") as GDScript).new()
	root.add_child(city)
	city.call("build")
	var look: Node = (load("res://look/look.gd") as GDScript).new()
	root.add_child(look)
	look.call("set_mood", "play")
	_cam = Camera3D.new()
	_cam.fov = 45.0
	_cam.far = 600.0
	root.add_child(_cam)
	_cam.current = true
	var layer := CanvasLayer.new()
	root.add_child(layer)
	_label = Label.new()
	_label.position = Vector2(40, 30)
	_label.add_theme_font_size_override("font_size", 30)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 8)
	layer.add_child(_label)
	_sound = AudioStreamPlayer.new()
	root.add_child(_sound)
	var centre: Vector3 = (city.get("marks") as Dictionary).get("plaza", Vector3(-7, 0.25, 17))
	_cam.look_at_from_position(centre + Vector3(5, 2, 0), centre + Vector3.UP)
	for i in 50:
		await _frame()
	var shots := OS.get_environment("SHOTS")
	if OS.has_environment("STREET"):
		await _street(city, centre, shots)
		print("FILM done")
		quit()
		return
	var only := OS.get_environment("ONLY")
	var warm: Array[Man] = [_man("brawler", 1, centre, Vector3.FORWARD), _man("thug", 2, centre, Vector3.BACK)]
	for i in 30:
		await _frame()
	for m in warm:
		m.free()
	print("FILM cut=%.3f" % (_frames / 60.0))
	var number := 0
	for row: Array in SHOW:
		var pair: String = row[0]
		if only != "" and not pair in only.split(","):
			continue
		var made := await _start(row, centre)
		if made.is_empty():
			print("FILM NO DUET ", pair)
			continue
		number += 1
		await _play(row, made, number, shots)
		for m: Man in [made.one, made.two]:
			m.queue_free()
	print("FILM done")
	quit()


## The two find a place and a build that the pair can be done with.
func _start(row: Array, centre: Vector3) -> Dictionary:
	var pair: String = row[0]
	var about := Moves.about(pair + "_a")
	for tries in 40:
		var turn := Vector3.FORWARD.rotated(Vector3.UP, (tries % 8) * TAU / 8.0)
		var at := centre + Vector3(tries / 8, 0, -(tries / 8)) * 1.3
		at.y = _ground(at)
		var one := _man(row[1], 3 + tries / 4, at, turn)
		var two := _man(row[2], 5 + tries % 4, at + turn, -turn)
		two.position = at + turn * Duet._apart(about, one.vis, two.vis)
		two.position.y = _ground(two.position)
		for i in 2:
			await _frame()
		var holds: String = "bat" if not "" in about.holds else Duet.holds_of(one.vis)
		var duet := Duet.try_start(one, two, about.tags, {"only": pair, "holds": holds, "others": []})
		if duet:
			return {"one": one, "two": two, "duet": duet, "axis": turn}
		one.free()
		two.free()
	return {}


func _play(row: Array, made: Dictionary, number: int, shots: String) -> void:
	var pair: String = row[0]
	var about := Moves.about(pair + "_a")
	var one: Man = made.one
	var two: Man = made.two
	var duet: Duet = made.duet
	var length := duet.length
	var axis: Vector3 = made.axis
	var side := axis.cross(Vector3.UP).normalized()
	# from the side with the longer free view
	var space := root.world_3d.direct_space_state
	var mid := (one.position + two.position) * 0.5 + Vector3.UP * 1.0
	var room := func(d: Vector3) -> float:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(mid, mid + d * 7.0, 1))
		return 7.0 if hit.is_empty() else mid.distance_to(hit.position)
	if room.call(-side) > room.call(side):
		side = -side
	var prop: MeshInstance3D = null
	if row[1] == "hero":
		prop = _prop(one, Vector3(0.21, 0.03, 0.8), Color(0.55, 0.09, 0.14))
	elif float(about.rod) > 0.0:
		prop = _prop(one, Vector3(0.035, 0.035, 0.62), Color(0.02, 0.02, 0.025))
	_label.text = "%d. %s%s" % [number, pair.replace("_", " "), "  (hero, board in hand)" if row[1] == "hero" else ""]
	var got := {}
	duet.contact.connect(func(_x: Node3D, _y: Node3D, blow: Dictionary) -> void:
		if blow.hit:
			var path := "res://assets/sfx/armor_hit_%d.wav" % (1 + number % 5)
			if ResourceLoader.exists(path):
				_sound.stream = load(path)
				_sound.play())
	duet.done.connect(func(r: Dictionary) -> void: got.merge(r))
	var at := float(about.at)
	var down: float = float(about.down) if about.down != null else minf(at + 0.8, length - 0.1)
	var moments := [0.1, maxf(0.2, at - 0.12), at + 0.03, at + 0.3, down + 0.1, length - 0.05]
	var shot := 0
	var clock := 0.0
	var look_at_ := mid
	var after := 0.55
	var up := false
	while true:
		var hips := (one.global_transform * one.vis.transform * one.vis.bone_position("hips") + two.global_transform * two.vis.transform * two.vis.bone_position("hips")) * 0.5
		look_at_ = hips if clock == 0.0 else look_at_.lerp(hips, 0.08)
		var aim := Vector3(look_at_.x, one.position.y + 0.85, look_at_.z)
		_cam.look_at_from_position(aim + side * 4.3 - axis * 0.9 + Vector3.UP * 0.75, aim)
		if prop:
			_hold(prop, one.vis, "L" if row[1] == "hero" else "R", 0.8 if row[1] == "hero" else 0.55, row[1] != "hero")
		await _frame()
		clock += 1.0 / 60.0
		if shots != "" and shot < 6 and clock >= moments[shot]:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%02d_%s_%d.png" % [shots, number, pair, shot])
			shot += 1
		if got.is_empty():
			continue
		if row[3] and got.down and not up:
			up = true
			after = 2.3
		if up and after < 1.9 and two.vis.downed:
			# up again, the way the gang does it
			two.vis.downed = false
			Moves.fight(two.vis, "up_front" if got.face_down else "up_back", -1.0, {"rate": 1.5, "blend": 0.3})
		after -= 1.0 / 60.0
		if after <= 0.0:
			break
	print("FILM scene=%s ok=%s why=%s down=%s len=%.2f" % [pair, got.ok, got.why, got.down, length])


func _street(city: Node3D, centre: Vector3, shots: String) -> void:
	var street: GDScript = (load("res://ai/crowd.gd") as GDScript).get_script_constant_map().Street
	var holder := Node3D.new()
	root.add_child(holder)
	var walk: Rail = (city.get("walks") as Array)[0]
	var from := walk.length * 0.3
	var at := Vector3(centre.x, _ground(centre), centre.z)
	print("FILM cut=%.3f" % (_frames / 60.0))
	for what: String in ["arrest", "march"]:
		var scene: Node3D = street.arrest(holder, at) if what == "arrest" else street.march(holder, walk, from)
		_label.text = what
		for i in 540:
			scene.call("step", 1.0 / 60.0)
			var people: Array = scene.get("people")
			if people.size() >= 2:
				var mid: Vector3 = ((people[0] as Node3D).global_position + (people[1] as Node3D).global_position) * 0.5 + Vector3.UP * 0.8
				var along: Vector3 = walk.tangent(from) if what == "march" else Vector3.FORWARD
				var side := along.cross(Vector3.UP).normalized()
				var space := root.world_3d.direct_space_state
				if not space.intersect_ray(PhysicsRayQueryParameters3D.create(mid, mid + side * 8.0, 1)).is_empty():
					side = -side
				_cam.look_at_from_position(mid + side * 6.5 + Vector3.UP * 1.2 - along * 2.0, mid)
			await _frame()
			if shots != "" and i % 90 == 60:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/%s_%d.png" % [shots, what, i / 90])
		print("FILM scene=%s bodies=%d" % [what, (scene.get("people") as Array).size()])
		scene.queue_free()
