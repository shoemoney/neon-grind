extends "res://tests/shot_voss.gd"
## shot_voss.gd for a box with no shot.sh (a film on the Mac): the stills are cut from the movie.
##   PASS="" SCRIPT=res://tests/film_voss_close.gd m5film.sh <tree> out.mp4 x 1     prints FILM at=<s> <name>

var _cut := -1


func save(path: String) -> void:
	if _cut < 0:
		return
	await create_timer(0.25).timeout
	print("FILM at=%.2f %s" % [(Engine.get_process_frames() - _cut) / 60.0, path.get_file().get_basename()])
	await create_timer(0.25).timeout


func _run() -> void:
	_cut = Engine.get_process_frames()
	print("FILM cut=%.3f" % (_cut / 60.0))
	await super()


## FAR=1: standing in the duel, held still, from 2.4 and 7 m: the same picture from any two trees.
func _far(_out: String) -> void:
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	await wait(0.6)
	boss.call("_resume", 2)
	boss.process_mode = Node.PROCESS_MODE_DISABLED
	var vis: Node3D = boss.get("vis")
	boss.rotation = Vector3(0, PI, 0)
	vis.rotation = Vector3.ZERO
	vis.call("locomotion", 0.0, 0.1)
	for n in 60:
		vis.call("advance", 1.0 / 60.0)
	put(center + Vector3(14, 0.2, -4))
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(cam)
	cam.fov = 40.0
	var ahead := -vis.global_basis.orthonormalized().z.rotated(Vector3.UP, 0.35)
	for shot: Array in [["near", 2.4, 3.1, 3.0], ["mid", 6.5, 2.4, 2.2]]:
		var look: Vector3 = vis.global_position + Vector3.UP * float(shot[2])
		cam.look_at_from_position(look + ahead * float(shot[1]) + Vector3.UP * (float(shot[3]) - float(shot[2]) + 0.3), look)
		cam.current = true
		await wait(1.0)
		cam.current = true
		await save(str(shot[0]))
	quit()
