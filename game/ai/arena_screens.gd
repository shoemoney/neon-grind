extends Node3D
## The fight on his own screens: a second little camera that sees the people and the throne and nothing else of the
## city, his name and health over it, drawn twelve times a second and hung on the four towers
## of world/parks/arena.gd.

const Park := preload("res://world/parks/arena.gd")
const Kit := preload("res://ui/ui_kit.gd")
const U := preload("ai_util.gd")
const Characters := preload("res://look/characters.gd")
const HeroLight := preload("res://look/hero_light.gd")
const SCREEN := preload("shaders/screen.gdshader")
const LAYER := 1 << 19
const SIZE := Vector2i(480, 270)
const EVERY := 1.0 / 12.0
const WORD_MARGIN := 36.0 ## the screen in the world crops its edges

var _view: SubViewport
var _cam: Camera3D
var _card: Control
var _boss: Node3D
var _left := 1.0
var _title := "BARON VOSS"
var _flash := 0.0
var _word := ""
var _word_t := 0.0
var _clock := 0.0
var _draw_t := 0.0


func build(center: Vector3, boss: Node3D) -> void:
	_boss = boss
	_view = SubViewport.new()
	_view.size = SIZE
	_view.positional_shadow_atlas_size = 0
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_view)
	_cam = Camera3D.new()
	_cam.cull_mask = LAYER | Characters.PEOPLE | Characters.NPC_LAYER | HeroLight.LAYER
	_cam.far = 22.0 # the crowds of the city are people too
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.11, 0.006, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.72, 0.68)
	env.ambient_light_energy = 1.7
	_cam.environment = env
	_view.add_child(_cam)
	_card = Control.new()
	_card.size = Vector2(SIZE)
	_card.draw.connect(_draw_card)
	_view.add_child(_card)
	var mat := ShaderMaterial.new()
	mat.shader = SCREEN
	mat.set_shader_parameter("feed", _view.get_texture())
	for s: Array in Park.SCREENS:
		var quad := QuadMesh.new()
		quad.size = s[2]
		var mi := U.mesh_node(quad, mat, self)
		var face: Vector3 = s[1]
		var at: Vector3 = s[0]
		mi.global_transform = Transform3D(Basis(Vector3.UP, atan2(face.x, face.z)), center + at)
	_join()
	G.boss_hp.connect(_on_hp)
	G.toast.connect(_on_toast)


func _on_hp(title: String, left: float) -> void:
	if left < 0.0:
		return
	if left < _left - 0.01:
		_flash = 1.0
	_left = left
	_title = title


func _on_toast(text: String, _kind: String) -> void:
	_word = text
	_word_t = 2.2


## The people on this terrace are already on layers of their own, apart from the city (look/characters.gd, hero_light.gd),
## so the camera only has to ask for those. The throne is not a person: it gets one more.
func _join() -> void:
	var throne: Node3D = _boss.get("_throne")
	for m: Node in throne.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).layers |= LAYER


func _process(delta: float) -> void:
	if _view == null or not is_instance_valid(_boss):
		return
	_clock += delta
	_flash = maxf(0.0, _flash - delta * 2.5)
	_word_t -= delta
	_draw_t -= delta
	if _draw_t > 0.0:
		return
	_draw_t = EVERY
	_frame()
	_card.queue_redraw()
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE


## His face from the front quarter, the same from the other side, and every third cut a wider one with the skater in it.
func _frame() -> void:
	var vis: Node3D = _boss.get("vis")
	var head: Vector3 = _boss.call("focus_point") + Vector3.UP * 0.8
	var sk: Skeleton3D = vis.get("skeleton") if vis else null
	if sk:
		var bone := sk.find_bone("head")
		if bone < 0:
			bone = sk.find_bone("Head")
		if bone >= 0:
			head = sk.global_transform * sk.get_bone_global_pose(bone).origin
	var ahead: Vector3 = U.player_pos() - _boss.global_position # he faces the skater, and the camera stands there
	ahead.y = 0.0
	ahead = ahead.normalized() if ahead.length() > 0.3 else Vector3.BACK # the skater right under him
	var cut := int(_clock / 3.5) % 3
	var look := head + Vector3.DOWN * 0.42
	var at: Vector3
	if cut == 2 and is_instance_valid(G.player):
		var me := U.player_pos() + Vector3.UP
		look = head.lerp(me, 0.4) + Vector3.DOWN * 0.3
		var line := me - head
		line.y = 0.0
		var side := Vector3.UP.cross(line).normalized() if line.length() > 0.3 else Vector3.RIGHT
		at = look + side * (line.length() * 0.8 + 5.0) + Vector3.UP * 0.8
		_cam.fov = 42.0
	else:
		at = head + ahead.rotated(Vector3.UP, 0.4 if cut == 0 else -0.35) * 6.0 + Vector3.UP * (0.5 if cut == 0 else 0.1)
		_cam.fov = 34.0
	if Vector2(at.x - look.x, at.z - look.z).length() > 0.3: # straight down has no right way up
		_cam.look_at_from_position(at, look)
	_cam.current = true


func _draw_card() -> void:
	var w := float(SIZE.x)
	var h := float(SIZE.y)
	if _flash > 0.0:
		_card.draw_rect(Rect2(0, 0, w, h), Color(1.0, 0.2, 0.12, 0.45 * _flash))
	_card.draw_rect(Rect2(14, 12, 108, 30), Color(0.75, 0.02, 0.05, 0.92))
	if fmod(_clock, 1.0) < 0.7:
		_card.draw_circle(Vector2(30, 27), 6.0, Color.WHITE)
	Kit.text(_card, Vector2(44, 35), "LIVE", 24, Color.WHITE, Kit.BOLD)
	Kit.text(_card, Vector2(w - 14, 36), "VOSS TV", 26, Color(1.0, 0.76, 0.3), Kit.WORDMARK, 2)
	_card.draw_rect(Rect2(0, h - 58, w, 58), Color(0.02, 0.0, 0.01, 0.86))
	Kit.text(_card, Vector2(16, h - 29), _title, 22, Color.WHITE, Kit.BOLD)
	_card.draw_rect(Rect2(16, h - 20, w - 32, 11), Color(0.25, 0.02, 0.05))
	_card.draw_rect(Rect2(16, h - 20, (w - 32) * _left, 11), Color(1.0, 0.72, 0.2))
	if _word_t > 0.0 and fmod(_word_t, 0.3) > 0.08:
		Kit.text(_card, Vector2(w * 0.5, h - 70), _word, Kit.fit(_word, 34, w - WORD_MARGIN * 2.0, Kit.WORDMARK), Color(1.0, 0.85, 0.4), Kit.WORDMARK, 1)
