class_name Humanoid
extends Node3D
## Procedurally animated skinned character. All maths happens in model space (faces -Z, +X right):
## every bone has a delta rotation from the canonical stance, springs smooth the deltas, two-bone IK
## overrides legs/arms, and the result is written to the Skeleton3D as local bone poses.

const Characters := preload("res://look/characters.gd")
const Plain := preload("res://look/plain.gd")
const BONES: PackedStringArray = [
	"hips", "spine", "chest", "neck", "head",
	"upper_arm.L", "forearm.L", "hand.L", "thigh.L", "shin.L", "foot.L",
	"upper_arm.R", "forearm.R", "hand.R", "thigh.R", "shin.R", "foot.R",
]
const PARENTS: PackedInt32Array = [-1, 0, 1, 2, 3, 2, 5, 6, 0, 8, 9, 2, 11, 12, 0, 14, 15]
## Spring stiffness per bone: low values lag behind and give follow-through.
const OMEGA: PackedFloat32Array = [18, 14, 12, 12, 14, 12, 11, 10, 20, 22, 22, 12, 11, 10, 20, 22, 22]
const LEG_L := 0
const LEG_R := 1
const ARM_L := 2
const ARM_R := 3
const CLAP_WRIST := 0.016 ## metres from the middle to a wrist when the palms touch, on a body of 1.8 m
const IK_CHAINS: Array = [[8, 9, 10], [14, 15, 16], [5, 6, 7], [11, 12, 13]]
const EMISSION: Dictionary = {"hero": 1.2, "thug": 1.3, "enforcer": 2.0}
## Until a kind has its own sculpt it borrows one: [stand-in model, height scale].
const STAND_INS: Dictionary = {"brawler": ["thug", 1.0], "gunner": ["thug", 0.97], "brute": ["thug", 1.14],
	"rider": ["thug", 0.98], "ped3": ["ped", 1.04], "ped4": ["ped2", 0.93]}
## Everybody who may be out on the pavement, ordered so that neighbours in the list differ most.
const STREET: PackedStringArray = ["ped5", "ped12", "ped7", "ped", "ped13", "ped11", "ped2", "ped8", "ped9", "ped10", "ped4", "ped6", "ped3"]
# ------------- mocap layer (crowds, gangs, cops and the boss; never the hero)
const MOCAP_SCRIPT := "res://player/mocap.gd"
## Mocap clips list bones arm.L arm.R leg.L leg.R: where each lands in BONES.
const FROM_CLIP: PackedInt32Array = [0, 1, 2, 3, 4, 5, 6, 7, 11, 12, 13, 8, 9, 10, 14, 15, 16]
const IDLES: PackedStringArray = ["idle_a", "idle_b", "idle_c", "idle_d", "wait_a"]
const READY: PackedStringArray = ["idle_a", "idle_c"] ## the gangs and Nova stand: nobody waits with his hands on his hips
const ON_GUARD: PackedStringArray = ["brawler", "thug", "gunner", "rider", "enforcer"] ## who stands so: elbows out, a gunner reads as a brawler
const WALKS: PackedStringArray = ["walk_a", "walk_b", "walk_c", "walk_d", "walk_f"]
const RUNS: PackedStringArray = ["run_a", "run_b", "run_c"]
const BLEND := 0.12
const CADENCE := [0.8, 1.25] ## how much faster or slower than its take a walk may be played
const HAND_SWING := 0.32 ## metres a free hand goes, front to back, at a walk
const STANCE := [0.55, 0.26] ## the share of a stride a foot is on the ground, walking and running
static var _own_bank: Dictionary = {} ## body and take -> own speed
var blend_s := BLEND ## how long the change that is running takes; every change that does not ask for more gets BLEND

signal anim_event(name: String)

## Anything with has(id) and clip(id); tests put a fake here. Null means player/mocap.gd.
static var mocap_source: Object
## clip id -> baked local-space frames, shared by every character.
static var _bank: Dictionary = {}
static var _spawned := 0
## Distances (m) from which a body gets by with less: [no fingers, loose parts or worn kit, no foot care or shadow].
const DETAIL: Array = [18.0, 34.0]
const CURLS: PackedStringArray = ["curl_a.L", "curl_b.L", "curl_a.R", "curl_b.R"]

var kind := "hero"
## The glb actually loaded (a stand-in while the kind has no sculpt of its own).
var model_kind := "hero"
var skeleton: Skeleton3D
var height := 1.8
## When true the owner calls clear_target / add_pose / set_ik / solve itself.
var manual := false
## Apply only every Nth frame (distance LOD).
var update_rate := 1
## Spring speed multiplier: raise it for snappy strikes.
var quickness := 1.0
## Damping ratio of the torso and arm springs: below 1 they overshoot and settle.
var damping := 1.0
## 0 upright jog, 1 hunched brawler charge. Picked per instance; override freely.
var run_style := 0
var _glows: Array[StandardMaterial3D] = []
var _own: Array[Material] = [] ## this person's own surface materials: held here so they outlive the mesh that shows them
var _outline: ShaderMaterial
## Loose things that keep moving when the pose holds: verlet strands pinned to a bone.
var _strands: Array[Dictionary] = []
var _strand_dt := 1.0 / 60.0
## Stepping feet: world anchors used while an action with "steps" runs.
var _foot_at := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _foot_from := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _foot_t := PackedFloat32Array([-1.0, -1.0])
var _foot_wait := PackedFloat32Array([-1.0, -1.0])
var _feet_live := false
var _gp_last := Vector3.INF
var _world_vel := Vector3.ZERO
static var _rim_shader: Shader
var ragdolling := false
var downed := false

var _seed := 0
var _pace := 1.0 ## personal playback rate
var _base: Array[Dictionary] = [] ## [idle, walk, run] baked clips, empty = procedural
var _base_done := false
var _m: Array[Quaternion] = []
var _sa: Array[Quaternion] = []
var _sb: Array[Quaternion] = []
var _speed_s := 0.0
var _loco_age := 0.0
var _cycles := 0
var _stride := 1.6
var _own_ms := 0.0 ## the ground speed of his walk in model space: what the planted foot of the take does under him
var _gait_drop := 0.0 ## how far his hips are down so that the feet reach the ground they are put on
var _w_move := 0.0
var _w_run := 0.0
var _clip: Dictionary = {} ## baked clip of the running action, empty = procedural keys
var _data: Dictionary = {} ## procedural entry of the running action
var _spec: Dictionary = {} ## Poses.CLIPS entry of the running action
var _clip_t := 0.0
var _rate := 1.0
var _combo := 0
var _fell := "back"
var _fresh := true
var _blend_next := false
var _blend_t := 1.0
var _blend_long := BLEND
var sits: Dictionary = {} ## a baked clip instead of standing and walking: he sits in it, and other actions go on top (Moves.Throne)
var _off: Array[Quaternion] = []
var _off_hips := Vector3.ZERO
var _xf := Transform3D()
var _last_at := Vector3.INF
var _last_yaw := 0.0
var _drift := Vector3.ZERO ## smoothed world velocity
var _turn := 0.0
var _accel := 0.0
var _heading := 0.0 ## legs turned toward the way the body really moves
var _backward := false
var _ground := 0.0
var _lock_at := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _lock_w := PackedFloat32Array([0.0, 0.0])
var _locked: Array[bool] = [false, false]
var _swings: Array[Dictionary] = []
var _visible_now := true
var joints: HeroJoints ## the bones that keep his knees and elbows round; null on everybody else

## 0 everything, 1 body only, 2 body only with a coarser mesh and no shadow. Set by distance.
var detail := 0
var outfit: Dictionary = {} ## this person's Outfit.pick()
var _build_scale := Vector3.ONE ## height and girth of this person; the skeleton lives inside it
var _worn: Array[MeshInstance3D] = []
var _brolly: Brolly
var _brolly_up := 1.0
var _curls := PackedInt32Array([-1, -1, -1, -1])
var _curl_rest: Array[Quaternion] = []
var _grip := PackedFloat32Array([-1.0, -1.0])
var _holds: Array[bool] = [false, false]
var _drape := 0.0 ## how far a downed body has gone limp
var _limp := 0.0
var _stagger := PackedVector3Array([Vector3.ZERO, Vector3.ZERO]) ## punches put the feet somewhere
var _dip := 0.0 ## how far the knees let the hips down: not something the floor pushes back up
var _heel := PackedFloat32Array([0.0, 0.0])
var _foot_yaw := PackedFloat32Array([0.0, 0.0]) ## world heading each sole was put down with
var _pivot := PackedFloat32Array([-1.0, -1.0]) ## 0..1 while that foot steps round to the new heading
var _pivot_from := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _pivot_yaw := PackedFloat32Array([0.0, 0.0])

var _mesh: MeshInstance3D
var _stance_w := 0.0 ## how far he has settled into standing about
var shows := false ## he carries something before his chest: a phone he reads as he walks, a box of popcorn
var _shown := 0.0
var _arms_down := 0.0 ## and how far his arms have come down beside him
var _head: MeshInstance3D ## when it is not the one of the body
var _dealt := false
var _bought_face := false ## see player/people.gd
var face: Face ## null for most: see tools/faces.py
var _idx := PackedInt32Array()
var _rest_p := PackedVector3Array()
var _rest_q: Array[Quaternion] = []
var _canon: Array[Quaternion] = []
var _cur: Array[Quaternion] = []
var _tgt: Array[Quaternion] = []
var _delta: Array[Quaternion] = [] ## solved model-space delta of each bone (from rest)
var _pos := PackedVector3Array() ## solved model-space joint positions
var _vel := PackedVector3Array()
var _hips_off := Vector3.ZERO
var _hips_vel := Vector3.ZERO
var _hips_tgt := Vector3.ZERO

var _ik_target := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
var _ik_pole := PackedVector3Array([Vector3.FORWARD, Vector3.FORWARD, Vector3.BACK, Vector3.BACK])
var _ik_weight := PackedFloat32Array([0, 0, 0, 0])
var _ik_end: Array[Quaternion] = [Quaternion(), Quaternion(), Quaternion(), Quaternion()]
var _ik_has_end: Array[bool] = [false, false, false, false]

var _speed := 0.0
var _phase := 0.0
var _clock := 0.0
var cheap := false ## one far back in a crowd: coarse mesh, no shadow, moved every third frame
var hands_up := 0 ## in a crowd: 1 holds a light up and waves it, 2 both arms in the air
var _raise_w := [0.0, 0.0]
var stand_as := -1 ## which of RESTS he stands in; a crowd deals them so that neighbours differ, else his own
var drum := 0 ## what he does with a noise maker: 1 beats two together before his chest, 2 waves one there, 0 lets it hang
var drum_w := 0.0
var floor_feet := false ## he sits on something lower than the chair the take was made on: his feet come down to the floor
var _clap_left := 0.0 ## seconds he still claps
var _clap_w := 0.0 ## how far his arms are in it
var _clap_wild := false
var _pose_name := ""
var _pose_blend := 0.0
var _action := ""
var _action_t := 0.0
var _look := Vector3.ZERO
var _look_weight := 0.0
var _look_turn := Vector2.ZERO ## where a passer-by's head is on its way to that, in radians
var _look_on := false
var _frame := 0
var _accum := 0.0
var _rag_vel := Vector3.ZERO
var _rag_spin := 0.0
var _rag_angle := 0.0
var _rag_floor := 0.0


## `person` picks the idle, walk and run clips and the phase; consecutive spawns never match.
static func create(kind_name: String, person: int = -1) -> Humanoid:
	var h := Humanoid.new()
	h.name = "Humanoid_" + kind_name
	h.kind = kind_name
	if person < 0 and Crew.has(kind_name) and not (People.CAST.has(kind_name) and People.ready()):
		person = Crew.deal(kind_name)
	elif person < 0:
		person = _spawned
		_spawned += 1
	h._seed = person
	h._pace = 0.92 + 0.16 * fposmod(person * 0.618, 1.0)
	h._phase = fposmod(person * 0.381, 1.0)
	h._build()
	h.run_style = person % 2
	# crowds never breathe in step
	h._clock = fposmod(person * 7.618, 20.0)
	return h


func _build() -> void:
	model_kind = kind
	var grow := 1.0
	var made: Dictionary = {}
	var bought := People.cast(kind, _seed)
	var coat := People.coat(bought, _seed)
	if not coat.is_empty():
		made = coat
		bought = ""
	elif bought != "":
		model_kind = bought
	elif Crew.has(kind): # a body of one sculpt with the head of another
		made = Crew.look(kind, _seed)
		Crew.put_on(kind, _seed, 1)
		_dealt = true
	if bought != "":
		pass
	elif not made.is_empty():
		model_kind = made.body
		# nearly as tall as his role is, whoever lent the body
		grow = lerpf(1.0, float(Outfit.fit(kind).height) / float(Outfit.fit(model_kind).height), 0.6)
	elif STAND_INS.has(kind) and not ResourceLoader.exists("res://assets/models/%s.glb" % kind):
		model_kind = STAND_INS[kind][0]
		grow = STAND_INS[kind][1]
	if People.is_fighter(model_kind): # as tall as whoever played the part before him: hit boxes and takedowns were made to that
		grow = float(Outfit.fit(kind).height) / float(Outfit.fit(model_kind).height)
	var path := "res://assets/models/%s.glb" % model_kind
	var scene: PackedScene = People.scene(model_kind) if People.has(model_kind) else (load(path) as PackedScene if ResourceLoader.exists(path) else null)
	if scene == null and grow == 1.0 and STAND_INS.has(kind):
		# the sculpt is on disk but not imported yet
		model_kind = STAND_INS[kind][0]
		grow = STAND_INS[kind][1]
		scene = load("res://assets/models/%s.glb" % model_kind)
	if scene == null:
		push_warning("Humanoid: missing model " + path)
		return
	var model: Node3D = scene.instantiate()
	add_child(model)
	# on the model, not on this node: owners set our scale for their own reasons
	_build_scale = Vector3.ONE * grow
	if Outfit.has(kind):
		outfit = People.pick(bought, _seed) if bought != "" else (Crew.wear(kind, _seed, coat, _seed) if not coat.is_empty() else Outfit.pick(kind, _seed))
		_build_scale *= Vector3(outfit.tall * outfit.wide, outfit.tall, outfit.tall * outfit.wide)
	model.scale *= _build_scale
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		push_warning("Humanoid: no skeleton in " + path)
		return
	skeleton = found[0]
	skeleton.child_entered_tree.connect(func(c: Node) -> void: # the engine adds one each time the skeleton enters the tree, and the street people are moved after ready
		if c is PhysicalBoneSimulator3D:
			_drop_simulator.call_deferred())
	ready.connect(_drop_simulator)
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	if not meshes.is_empty():
		_mesh = meshes[0]
		for other: MeshInstance3D in meshes: # Voss's gauntlet comes with the sculpt, beside the body
			if not other.name.begins_with("Worn_"):
				_mesh = other
		_setup_material()
	var count := BONES.size()
	_idx.resize(count)
	_rest_p.resize(count)
	_pos.resize(count)
	_vel.resize(count)
	for i in count:
		_idx[i] = skeleton.find_bone(BONES[i])
		assert(_idx[i] >= 0, "Humanoid: bone missing " + BONES[i])
		var rest := skeleton.get_bone_global_rest(_idx[i])
		_rest_p[i] = rest.origin
		_pos[i] = rest.origin
		_rest_q.append(rest.basis.get_rotation_quaternion())
		_cur.append(Quaternion())
		_tgt.append(Quaternion())
		_delta.append(Quaternion())
		_canon.append(Quaternion())
		_m.append(Quaternion())
		_off.append(Quaternion())
	_sa.resize(count)
	_sb.resize(count)
	_find_swings()
	_find_curls()
	joints = HeroJoints.of(skeleton)
	if not made.is_empty() and made.head != made.body:
		_set_head(made)
	height = _rest_p[4].y / 0.897
	_bought_face = People.has(model_kind) or not made.is_empty() and People.has(made.head)
	if _bought_face: # as set_detail(0) has it
		_mesh.lod_bias = 0.7
		if _head:
			_head.lod_bias = 0.7
	face = Face.of(self, kind, skeleton, _mesh, _seed)
	_add_accessories()
	_wear()
	for sx: float in [-1.0, 1.0]:
		var base := 5 if sx < 0.0 else 11
		var upper := (_rest_p[base + 1] - _rest_p[base]).normalized()
		var fore := (_rest_p[base + 2] - _rest_p[base + 1]).normalized()
		_canon[base] = Quaternion(Vector3(sx * 0.13, -1.0, 0.0).normalized(), upper).inverse()
		_canon[base + 1] = Quaternion(Vector3(sx * 0.05, -1.0, -0.07).normalized(), fore).inverse()
		_canon[base + 2] = _canon[base + 1]


## The engine gives every skeleton a simulator for physical bones, and runs it each time the body is posed. Nobody
## here has physical bones: the falls are clips and fold.gd.
func _drop_simulator() -> void:
	for c: Node in skeleton.get_children(true):
		if c is PhysicalBoneSimulator3D:
			(c as PhysicalBoneSimulator3D).active = false


## Another sculpt's head on these shoulders; the shader hides the one that came with the body.
func _set_head(made: Dictionary) -> void:
	_head = MeshInstance3D.new()
	_head.name = "Head"
	_head.mesh = Crew.head_mesh(made.head)
	_head.skin = Crew.head_skin(made.body, made.head, skeleton)
	skeleton.add_child(_head)
	_head.skeleton = _head.get_path_to(skeleton)
	Outfit.colour(_head, made.head, outfit, true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _dealt:
		Crew.put_on(kind, _seed, -1)


func _setup_material() -> void:
	_glows.clear()
	_own.clear()
	if People.has(model_kind):
		People.colour(_mesh, model_kind, outfit)
		return
	if Outfit.has(model_kind) and _mesh.mesh.get_surface_count() == 1:
		Outfit.apply_material(_mesh, model_kind)
		if _mesh.mesh.surface_get_material(0) is ShaderMaterial:
			if not outfit.is_empty():
				Outfit.colour(_mesh, model_kind, outfit)
			return
	for surface in _mesh.mesh.get_surface_count():
		var source := _mesh.mesh.surface_get_material(surface) as StandardMaterial3D
		if source == null:
			continue
		var m := source
		var title := source.resource_name
		if title.begins_with("mouth_"):
			m = Plain.tidy(source.duplicate() as StandardMaterial3D)
			_mesh.set_surface_override_material(surface, m)
			_own.append(m)
			continue
		if title == "face_eyes": # Face dresses them
			continue
		var is_head := title.begins_with("hero_head")
		var mask_path := "res://assets/models/chars/%s_skin.png" % ("hero_head" if is_head else model_kind)
		if (kind == "hero" or kind == "boss") and not title.begins_with("collar"):
			m = source.duplicate() as StandardMaterial3D
			_own.append(m)
			# the wet look lives in the roughness maps: a clear coat ignores the normal map and turns
			# cloth into vinyl and skin into plastic
			if is_head:
				m.metallic_specular = 0.35
			if title == "hero_hand_skin": # all of it is skin: no mask
				m.subsurf_scatter_enabled = true
				m.subsurf_scatter_skin_mode = true
				m.subsurf_scatter_strength = 0.35
			elif ResourceLoader.exists(mask_path):
				m.subsurf_scatter_enabled = true
				m.subsurf_scatter_skin_mode = true
				m.subsurf_scatter_strength = 0.35
				m.subsurf_scatter_texture = load(mask_path)
		if title == "collar_glow" or (m.emission_enabled and (model_kind == "hero" or model_kind == "thug")):
			# these emission maps are grey masks, tinted here
			if m == source:
				m = source.duplicate() as StandardMaterial3D
				_own.append(m)
			m.emission_enabled = true
			m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY if m.emission_texture else BaseMaterial3D.EMISSION_OP_ADD
			m.emission = Color("ff2e88") if model_kind == "thug" else Color("19b5ff")
			_glows.append(m)
		# the crowd shares materials; only the energy differs per kind, so set it on the resource
		if m.emission_enabled:
			m.emission_energy_multiplier = EMISSION.get(model_kind, 1.5)
		if m == source and title.begins_with("collar"):
			m = source.duplicate() as StandardMaterial3D
			_own.append(m)
		if m != source: # finished: now it may go on the mesh (Characters.wear says why)
			m = Characters.wear(m, "" if title.begins_with("collar") else model_kind)
			if kind == "hero" and title.begins_with("hero_"): # the same exposure as the skin round his eyes, in linear light
				var tone := Characters.hero_tone()
				m.albedo_color = Color(tone, tone, tone).linear_to_srgb()
			_mesh.set_surface_override_material(surface, m)


## Colour of the glowing piping (hero and thugs).
func set_glow(color: Color) -> void:
	if _mesh and _mesh.mesh.surface_get_material(0) is ShaderMaterial:
		_mesh.set_instance_shader_parameter("glow_tint", color)
		if _head:
			_head.set_instance_shader_parameter("glow_tint", color)
	for m in _glows:
		m.emission = color


## Gang roles read at a distance: trim colour, a rim outline in the same colour, and bulk for brutes.
func set_archetype(archetype: String, color: Color = Color.BLACK) -> void:
	var colors := {"brawler": Color("ff2e88"), "pistol": Color("ff5a1f"), "rider": Color("8f4dff"), "brute": Color("ffc2e2")}
	if color == Color.BLACK:
		color = colors.get(archetype, Color("ff2e88"))
	set_glow(color)
	if _mesh:
		if _outline == null:
			_outline = ShaderMaterial.new()
			_outline.shader = _outline_shader()
		var outline := _outline.duplicate() as ShaderMaterial
		outline.set_shader_parameter("tint", color)
		_mesh.material_overlay = outline
		if _head:
			_head.material_overlay = outline
	scale = Vector3.ONE * (1.16 if archetype == "brute" else 1.0)


static func _outline_shader() -> Shader:
	if _rim_shader == null:
		_rim_shader = Shader.new()
		_rim_shader.code = """shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back, shadows_disabled, fog_disabled; // added light: fog on it would show as a pale shape
uniform vec4 tint : source_color;
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = tint.rgb * rim * 1.1;
}
"""
	return _rim_shader


# ---------------------------------------------------------------- public API

## Dress as person `id`: crowds call this so that people standing together never match.
func set_outfit(id: int) -> void:
	if outfit.is_empty() or _mesh == null or outfit.has("crew"): # the clothes of a look belong together
		return
	var next := People.pick(model_kind, id) if People.has(model_kind) else Outfit.own(kind, id)
	# build and worn kit were settled when he was made; only the colours change
	for key: String in ["top", "legs", "hair", "skin"]:
		outfit[key] = next[key]
	if _mesh.mesh.surface_get_material(0) is ShaderMaterial:
		Outfit.colour(_mesh, model_kind, outfit)


static func detail_for(distance: float) -> int:
	return 0 if distance < float(DETAIL[0]) else (1 if distance < float(DETAIL[1]) else 2)


func set_detail(level: int) -> void:
	if level == detail or _mesh == null:
		return
	detail = level
	_mesh.lod_bias = [1.0, 0.7, 0.4][level] * (0.7 if _bought_face else 1.0) # those are finer meshes to begin with
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if level == 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if _head:
		_head.lod_bias = _mesh.lod_bias
		_head.cast_shadow = _mesh.cast_shadow
	for mi in _worn:
		# the big class shape stays: it is how you tell them apart from afar
		mi.visible = level == 0 or mi.has_meta("class_shape")
		mi.cast_shadow = _mesh.cast_shadow


## Bone space to world: our transform with this person's build inside it.
func _space() -> Transform3D:
	var xf := get_global_transform_interpolated() if is_physics_interpolated_and_enabled() else global_transform
	return Transform3D(xf.basis * Basis.from_scale(_build_scale), xf.origin)


func set_pose(pose_name: String, blend: float) -> void:
	_pose_name = pose_name
	_pose_blend = clampf(blend, 0.0, 1.0)


func locomotion(speed: float, delta: float) -> void:
	_speed = absf(speed)
	_loco_age = 0.0
	if _speed > 0.05 and _base.is_empty():
		_phase = fposmod(_phase + delta * _speed / _cycle_length(), 1.0)


## Unknown names are ignored, so callers may ask for actions this build does not have.
## An empty name ends whatever he is passing the time with.
func play_action(action: String) -> void:
	# clapping is a matter for the arms alone: it goes over whatever the rest of him is doing, standing or in a chair
	if action == "clap" or action == "clap_wild":
		if not (downed or ragdolling):
			_clap_wild = action == "clap_wild"
			_clap_left = 2.0 + fposmod(_seed * 0.427, 1.2)
		return
	stop_clap()
	if action == "":
		if _action != "" and (_spec.get("loop", false) or _data.get("loop", false)):
			_end_action("")
		return
	if not (Poses.ACTIONS.has(action) or Poses.CLIPS.has(action)):
		return
	if action == "getup":
		if ragdolling:
			return
		downed = false
	elif (downed or ragdolling) and action != "fall":
		return
	var spec: Dictionary = Poses.CLIPS.get(action, {})
	var data: Dictionary = Poses.ACTIONS.get(spec.get("proc", action), {})
	if kind == "boss":
		data = Poses.ACTIONS.get("voss_" + action, data) ## his own point and laugh, back to his own idle
	if _action == action and (spec.get("loop", data.get("loop", false)) or action == "block"):
		return
	_begin(action, spec, data)


func _begin(action: String, spec: Dictionary, data: Dictionary) -> void:
	_combo += 1
	_action = action
	_action_t = 0.0
	_spec = spec
	_data = data
	_clip = _action_clip(action, spec)
	_blend_next = true
	_clip_t = 0.0
	if not _clip.is_empty():
		var events: Dictionary = _clip.events
		if action == "fall" or action == "tumble":
			_clip_t = _clip.onset
		if spec.has("lead") and events.has("hit"):
			# line the clip's contact frame up with the moment gameplay lands the blow
			_clip_t = maxf(0.0, float(events.hit) - float(spec.lead))
		if spec.get("loop", data.get("loop", false)):
			_rate = _pace
			_clip_t = fposmod(_seed * 0.77, float(_clip.length))
		else:
			_rate = clampf((float(_clip.length) - _clip_t) / _duration(), 1.0, 3.0)
	if data.has("steps") and _clip.is_empty():
		# every startle takes at least one step with each foot
		_speed = 0.0
		_feet_live = false
		_foot_wait[0] = 0.0
		_foot_wait[1] = 0.0 if data.has("hop") else 0.16
	if action == "fall":
		downed = true


func _duration() -> float:
	# retimed only when a clip plays; procedural keys keep their authored length
	if _clip.is_empty() and _data.has("dur"):
		return float(_data.dur)
	return float(_spec.get("dur", _data.get("dur", 1.0)))


## The face, for those who have one (the hero and Voss; on anybody else these do nothing). Each call holds its
## channel while it keeps coming and for a quarter of a second after; then the face lives by itself again.
## Opens the mouth: 0 shut, 1 as far as it goes. Meant to be fed the loudness of a line, every frame.
func set_jaw(open: float) -> void:
	if face:
		face.jaw(open)


## Eyes only, relative to the head: degrees to his left (limit 35) and up (limit 25).
func set_gaze(yaw: float, pitch: float) -> void:
	if face:
		face.gaze(yaw, pitch)


## 0 open as sculpted, 1 shut, down to -0.4 wider than at rest.
func set_lids(closed: float) -> void:
	if face:
		face.lids(closed)


## -1 down and together, +1 up.
func set_brows(left: float, right: float) -> void:
	if face:
		face.brows(left, right)


## -1 corners down, +1 a smile.
func set_mouth(corners: float) -> void:
	if face:
		face.mouth(corners)


## Eyes on a point of the world, whatever turns the head.
func look_at_point(at: Vector3, seconds: float = 0.25) -> void:
	if face:
		face.aim(at, seconds)


func blink() -> void:
	if face:
		face.blink()


## A passing mood: "grimace", "grin", "smile", "scorn".
func feel(mood: String, seconds: float = 1.2) -> void:
	if face:
		face.feel(mood, seconds)


func clapping() -> bool:
	return _clap_left > 0.0


func stop_clap() -> void:
	_clap_left = 0.0


## How often his hands meet in a second.
func clap_rate() -> float:
	return 3.0 + fposmod(_seed * 0.373 + _pace * 7.31, 1.0)


## The hands before the chest, apart and together again. Laid over the pose with the arm solver, after everything else has had
## its say, so it works on every body over any clip; the chest carries them, so they go along when he leans or hunches.
## Every seated take leaves the soles some 10 cm in the air on a body shorter in the shin than the actor. Each foot that is
## near the floor goes down to it, the knee opening as it must; one that is held up high stays where it is.
func _feet_down() -> void:
	for limb in 2:
		var chain: Array = IK_CHAINS[limb]
		var hip := _pos[chain[0]]
		var knee := _pos[chain[1]]
		var foot := _pos[chain[2]]
		var above := foot.y - _rest_p[chain[2]].y
		var drop := above * (1.0 - smoothstep(0.16, 0.26, above))
		if drop < 0.005:
			continue
		set_ik(limb, foot - Vector3(0.0, drop, 0.0), knee - (hip + foot) * 0.5, 1.0)
		set_ik_end(limb, _delta[chain[2]])


## An arm, or both, straight up over the head and swaying, over whatever the body does.
func _raise(dt: float) -> void:
	for n in 2:
		var on := 1.0 if (hands_up == 2 or hands_up == 1 and n == 1) and not downed and not ragdolling and not (n == 0 and _holds[0]) and _clap_left <= 0.0 else 0.0
		_raise_w[n] = 0.0 if _clap_w > 0.0 else move_toward(_raise_w[n], on, dt * 4.0) # clapping hands are not also in the air
		if _raise_w[n] <= 0.0:
			continue
		var sign_ := -1.0 if n == 0 else 1.0
		var limb := ARM_L if n == 0 else ARM_R
		var k := height / 1.8
		var frame := _delta[2]
		var wave := sin(_clock * (5.0 + fposmod(_seed * 0.37, 1.5)) + _seed)
		var high := 0.55 if hands_up == 2 else 0.1 # one light is waved before the chest, only both arms go up over the head
		var at := _pos[2] + frame * (Vector3(sign_ * (0.25 + 0.05 * hands_up) + 0.19 * wave, high + 0.08 * absf(wave), -0.27) * k)
		set_ik(limb, at, frame * Vector3(sign_, -0.2, 0.5), _raise_w[n])


## Two thunder sticks knocked together before his chest, or one glow stick swung there from side to side.
func _drum(dt: float) -> void:
	var on := drum > 0 and not (downed or ragdolling or _holds[0]) and _action == ""
	drum_w = move_toward(drum_w, 1.0 if on else 0.0, dt * 3.5)
	if drum_w <= 0.0:
		return
	var k := height / 1.8
	var frame := _delta[2]
	var rate := 1.7 + 0.7 * fposmod(_seed * 0.373, 1.0)
	var turn := _clock * rate + fposmod(_seed * 0.193, 1.0)
	if drum == 2:
		var sway := sin(TAU * turn * 0.7)
		set_ik(ARM_R, _pos[2] + frame * (Vector3(0.17 + 0.17 * sway, 0.08 + 0.05 * absf(sway), -0.3) * k), frame * Vector3(1.0, -1.0, 0.3), drum_w)
		return
	var open := smoothstep(0.15, 1.0, absf(sin(PI * turn)))
	for n in 2:
		var sign_ := -1.0 if n == 0 else 1.0
		set_ik(ARM_L if n == 0 else ARM_R, _pos[2] + frame * (Vector3(sign_ * (0.085 + 0.13 * open), 0.02, -0.29) * k), frame * Vector3(sign_, -1.0, 0.25), drum_w)


func _clap(dt: float) -> void:
	if _clap_left <= 0.0 and _clap_w <= 0.0:
		return
	if downed or ragdolling or _holds[0]: # nobody claps with one hand: the umbrella stays where it is
		_clap_left = 0.0
		_clap_w = 0.0
		return
	_clap_left = maxf(0.0, _clap_left - dt)
	_clap_w = move_toward(_clap_w, 1.0 if _clap_left > 0.0 else 0.0, dt * 6.0)
	var k := height / 1.8
	var rate := clap_rate()
	var swing := (0.17 if _clap_wild else 0.075) * (0.8 + fposmod(_seed * 0.731, 0.4))
	# flat at the bottom, so that the hands rest together for a frame or two and are seen to touch
	var open := smoothstep(0.22, 1.0, absf(sin(PI * (rate * _clock + fposmod(_seed * 0.193, 1.0)))))
	# the wrists, not the palms: those are half a hand further on, and meet when the wrists are this far from the middle
	var side := CLAP_WRIST * k + swing * open * k
	var up := (0.19 if _clap_wild else 0.03) + (0.03 * open if _clap_wild else 0.0)
	var frame := _delta[2]
	var at := _pos[2] + frame * (Vector3(0.0, up, -0.27) * k)
	for n in 2:
		var sign_ := -1.0 if n == 0 else 1.0
		var limb := ARM_L if n == 0 else ARM_R
		set_ik(limb, at + frame * Vector3(sign_ * side, 0.0, 0.0), frame * Vector3(sign_, -1.0, 0.25), _clap_w)
		# fingers up and forward, the palm toward the other one
		var chain: Array = IK_CHAINS[limb]
		var along: Vector3 = _rest_q[chain[2]] * Vector3.UP # the way his own hand bone lies: not quite the forearm's
		var hand := _frame_of(frame * Vector3(0.0, 0.57, -0.82), frame * Vector3(-sign_, 0.0, 0.0)) * _frame_of(along, Vector3.DOWN).inverse()
		set_ik_end(limb, hand.get_rotation_quaternion())


func current_action() -> String:
	return _action


## Stand back up after a fall / ragdoll (pooled NPCs).
func revive() -> void:
	downed = false
	ragdolling = false
	_action = ""
	_clip = {}
	_rag_angle = 0.0
	_fresh = true
	_speed_s = 0.0
	_ground = 0.0
	_drape = 0.0
	_limp = 0.0
	_lock_w[0] = 0.0
	_lock_w[1] = 0.0
	transform = Transform3D(Basis(Vector3.UP, rotation.y).scaled_local(scale), position)


func ragdoll_launch(vel: Vector3) -> void:
	if not is_inside_tree():
		return
	ragdolling = true
	downed = true
	_action = ""
	_rag_vel = vel + Vector3.UP * maxf(0.0, 3.0 - vel.y)
	_rag_spin = 5.0 + minf(vel.length() * 0.5, 6.0)
	_rag_angle = 0.0
	_rag_floor = global_position.y
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 30.0, 1))
	if not hit.is_empty():
		_rag_floor = (hit.position as Vector3).y
	# which way he goes over, seen from where he faces
	var local := global_basis.inverse() * vel
	_fell = ("front" if local.z < 0.0 else "back") if absf(local.z) >= absf(local.x) else "side"
	_begin("fall", Poses.CLIPS.fall, Poses.ACTIONS.fall)
	if _clip.is_empty():
		_action = ""
	else:
		# stretch the fall so the body meets the floor in the clip when it does in the world
		var air := (_rag_vel.y + sqrt(_rag_vel.y * _rag_vel.y + 32.0 * maxf(0.0, from.y - 1.0 - _rag_floor))) / 16.0
		_rate = clampf((float(_clip.ground) - _clip_t) / maxf(air, 0.1), 0.6, 2.2)


func set_look(target: Vector3) -> void:
	_look = target
	_look_on = true


func clear_look() -> void:
	_look_on = false


## Model-space position of a bone's joint as of the last solve.
func bone_position(bone: String) -> Vector3:
	return _pos[BONES.find(bone)] * _build_scale


func rest_position(i: int) -> Vector3:
	return _rest_p[i]


## Height of the ankle joint above the sole.
func ankle_height() -> float:
	return _rest_p[10].y * _build_scale.y


func leg_length() -> float:
	return _rest_p[8].distance_to(_rest_p[9]) + _rest_p[9].distance_to(_rest_p[10])


# ---------------------------------------------------------------- pose composition

func clear_target() -> void:
	for i in _tgt.size():
		_tgt[i] = Quaternion()
	_hips_tgt = Vector3.ZERO
	for i in 4:
		_ik_weight[i] = 0.0
		_ik_has_end[i] = false


static func pose_quat(i: int, deg: Vector3) -> Quaternion:
	if i >= 5:
		var side := -1.0 if i < 11 else 1.0
		# (flex, yaw outward, lift outward) -> body-space Euler
		deg = Vector3(deg.x, -deg.y * side, deg.z * side)
	return Quaternion.from_euler(deg * (PI / 180.0))


## Blend the target toward a pose dictionary (bones not listed are left alone).
func add_pose(pose: Dictionary, weight: float) -> void:
	if weight <= 0.001:
		return
	for key: String in pose:
		if key == "_hips":
			_hips_tgt = _hips_tgt.lerp(pose[key] * (height / 1.8), weight)
			continue
		var i := BONES.find(key)
		_tgt[i] = _tgt[i].slerp(pose_quat(i, pose[key]), minf(weight, 1.0))


## Add a rotation on top of the current target.
func add_rotation(i: int, deg: Vector3) -> void:
	_tgt[i] = pose_quat(i, deg) * _tgt[i]


func add_hips(offset: Vector3) -> void:
	_hips_tgt += offset


## Angular impulse for follow-through (rad/s, model space).
func kick(i: int, impulse: Vector3) -> void:
	_vel[i] += impulse


func set_ik(limb: int, target: Vector3, pole: Vector3, weight: float) -> void:
	_ik_target[limb] = target
	_ik_pole[limb] = pole
	_ik_weight[limb] = weight


## Model-space delta rotation for the foot or hand at the end of an IK limb.
func set_ik_end(limb: int, rot: Quaternion) -> void:
	_ik_end[limb] = rot
	_ik_has_end[limb] = true


## Snap the springs to the current target (teleports, spawns, tests).
func snap() -> void:
	for i in _tgt.size():
		_cur[i] = _tgt[i]
		_vel[i] = Vector3.ZERO
	_hips_off = _hips_tgt
	_hips_vel = Vector3.ZERO


# ---------------------------------------------------------------- solve

func solve(delta: float) -> void:
	if skeleton == null:
		return
	var dt := minf(delta, 0.1)
	_strand_dt = dt
	for i in _cur.size():
		_spring(i, dt)
	var w := 18.0
	var decay := exp(-w * dt)
	var x := _hips_off - _hips_tgt
	var t := (_hips_vel + x * w) * dt
	_hips_vel = (_hips_vel - t * w) * decay
	_hips_off = _hips_tgt + (x + t) * decay
	_fk()
	if kind != "hero":
		_guard_arms()
	_clap(dt)
	_raise(dt)
	_drum(dt)
	for limb in 4:
		if _ik_weight[limb] > 0.001:
			_solve_ik(limb)
	_write()


## The mocap path: the clips already move like people, so no springs. Changes of clip are
## hidden by inertialisation: keep the difference at the switch and fade it out.
func _solve_direct(delta: float, plant: bool) -> void:
	var dt := minf(delta, 0.1)
	_strand_dt = dt
	if _blend_next and not _fresh:
		for i in 17:
			var diff := _cur[i] * _tgt[i].inverse()
			_off[i] = -diff if diff.w < 0.0 else diff
		_off_hips = _hips_off - _hips_tgt
		_blend_t = 0.0
		_blend_long = blend_s
		blend_s = BLEND
	_blend_next = false
	_fresh = false
	_blend_t += dt
	if _blend_t < _blend_long:
		var k := 1.0 - smoothstep(0.0, _blend_long, _blend_t)
		for i in 17:
			_cur[i] = Quaternion.IDENTITY.slerp(_off[i], k) * _tgt[i]
		_hips_off = _hips_tgt + _off_hips * k
	else:
		for i in 17:
			_cur[i] = _tgt[i]
		_hips_off = _hips_tgt
	_hips_vel = Vector3.ZERO
	_fk()
	if _action != "" and _clip.is_empty() and kind != "hero":
		_guard_arms()
	if plant:
		_plant_feet(dt)
	else:
		_lock_w[0] = 0.0
		_lock_w[1] = 0.0
		_ground = 0.0
		_locked[0] = false
		_locked[1] = false
		if not ragdolling:
			_above_floor(downed)
		_go_limp(dt)
		if floor_feet:
			_feet_down()
	_clap(dt)
	_raise(dt)
	_drum(dt)
	if plant and kind.begins_with("ped"):
		_swing_arms()
	for limb in 4:
		if _ik_weight[limb] > 0.001:
			_solve_ik(limb)
	_write()


func _fk() -> void:
	_m[0] = _cur[0]
	_delta[0] = _cur[0]
	_pos[0] = _rest_p[0] + _hips_off
	for i in range(1, 17):
		var p := PARENTS[i]
		_m[i] = _m[p] * _cur[i]
		_delta[i] = _m[i] * _canon[i]
		_pos[i] = _pos[p] + _delta[p] * (_rest_p[i] - _rest_p[p])


func _spring(i: int, dt: float) -> void:
	var w := OMEGA[i] * quickness
	var err := _cur[i] * _tgt[i].inverse()
	if err.w < 0.0:
		err = -err
	var v := Vector3(err.x, err.y, err.z)
	var sine := v.length()
	var x := v * (2.0 * atan2(sine, err.w) / sine) if sine > 0.00001 else Vector3.ZERO
	# legs (and the hips) stay critically damped so the feet never chatter
	var z := 1.0 if i == 0 or i == 8 or i == 9 or i == 10 or i >= 14 else damping
	var steps := 1 + int(w * dt * 3.0)
	var h := dt / steps
	for n in steps:
		_vel[i] = (_vel[i] - x * (w * w * h)) / (1.0 + 2.0 * z * w * h + w * w * h * h)
		x += _vel[i] * h
	var angle := x.length()
	_cur[i] = (Quaternion(x / angle, angle) * _tgt[i]).normalized() if angle > 0.00001 else _tgt[i]


## Nobody stands like a scarecrow: an upper arm never goes more than 45 degrees out from the side,
## and both are never out past 35 at once. Celebrations, tumbles and knockdowns are free.
func _guard_arms() -> void:
	if ragdolling or downed or _action in ["cheer", "tumble", "fall", "dive"]:
		return
	var striking := _action in ["punch", "swing_a", "swing_b", "block"]
	var out := [0.0, 0.0]
	for n in 2:
		var a := 5 if n == 0 else 11
		var side := _delta[2] * Vector3(-1.0 if n == 0 else 1.0, 0, 0)
		out[n] = asin(clampf((_pos[a + 1] - _pos[a]).normalized().dot(side), -1.0, 1.0))
	var limit := [PI if striking else deg_to_rad(44.0), PI if striking else deg_to_rad(44.0)]
	var wide := deg_to_rad(34.0)
	if out[0] > wide and out[1] > wide:
		limit[0 if out[0] < out[1] else 1] = deg_to_rad(20.0)
	for n in 2:
		if out[n] <= limit[n]:
			continue
		var a := 5 if n == 0 else 11
		var side := _delta[2] * Vector3(-1.0 if n == 0 else 1.0, 0, 0)
		var dir := (_pos[a + 1] - _pos[a]).normalized()
		var flat := dir - side * dir.dot(side)
		if flat.length_squared() < 0.0001:
			flat = _delta[2] * Vector3.DOWN
		var want := side * sin(limit[n]) + flat.normalized() * cos(limit[n])
		var turn := Quaternion(dir, want.normalized())
		for k in 3:
			_delta[a + k] = turn * _delta[a + k]
		_pos[a + 1] = _pos[a] + _delta[a] * (_rest_p[a + 1] - _rest_p[a])
		_pos[a + 2] = _pos[a + 1] + _delta[a + 1] * (_rest_p[a + 2] - _rest_p[a + 1])


## Feet stay put on the ground until the body leaves them behind, then pick up and land: no gliding.
func _step_feet(delta: float, hop: bool) -> void:
	if not is_inside_tree():
		return
	var xf := _space()
	if _gp_last.is_finite() and delta > 0.0:
		_world_vel = _world_vel.lerp((xf.origin - _gp_last) / delta, minf(1.0, delta * 20.0))
	_gp_last = xf.origin
	if not _feet_live:
		_feet_live = true
		_world_vel = Vector3.ZERO
		for i in 2:
			_foot_at[i] = xf * _rest_p[10 if i == 0 else 16]
			_foot_t[i] = -1.0
	var lead := Vector3(_world_vel.x, 0.0, _world_vel.z).limit_length(5.0) * 0.11
	var inv := xf.affine_inverse()
	for i in 2:
		var ankle := 10 if i == 0 else 16
		var home := xf * _rest_p[ankle]
		if _foot_t[i] < 0.0:
			var due := false
			if _foot_wait[i] >= 0.0:
				_foot_wait[i] -= delta
				due = _foot_wait[i] < 0.0
			var left := Vector2(_foot_at[i].x - home.x, _foot_at[i].z - home.z).length()
			if due or left > 0.55 or (left > 0.26 and (hop or _foot_t[1 - i] < 0.0)):
				_foot_wait[i] = -1.0
				_foot_from[i] = _foot_at[i]
				_foot_t[i] = 0.0
		var at := _foot_at[i]
		if _foot_t[i] >= 0.0:
			_foot_t[i] += delta / (0.2 if hop else 0.14)
			var k := clampf(_foot_t[i], 0.0, 1.0)
			# a sideways shuffle also splays a touch, so two feet never land on one spot
			var goal := home + lead + xf.basis.x * (-0.05 if i == 0 else 0.05)
			at = _foot_from[i].lerp(goal, smoothstep(0.0, 1.0, k)) + Vector3.UP * sin(k * PI) * (0.2 if hop else 0.13)
			if _foot_t[i] >= 1.0:
				_foot_at[i] = goal
				_foot_t[i] = -1.0
		else:
			at = _foot_at[i]
		var limb := LEG_L if i == 0 else LEG_R
		set_ik(limb, inv * at, Vector3(_rest_p[ankle].x * 0.8, 0.0, -1.0), 1.0)
		set_ik_end(limb, Quaternion())


static func _frame_of(dir: Vector3, pole: Vector3) -> Basis:
	var z := pole - dir * pole.dot(dir)
	if z.length_squared() < 0.000001:
		z = dir.cross(Vector3.RIGHT)
	z = z.normalized()
	return Basis(dir.cross(z), dir, z)


func _solve_ik(limb: int) -> void:
	var chain: Array = IK_CHAINS[limb]
	var a: int = chain[0]
	var b: int = chain[1]
	var c: int = chain[2]
	var w := minf(_ik_weight[limb], 1.0)
	var rest_upper := _rest_p[b] - _rest_p[a]
	var rest_lower := _rest_p[c] - _rest_p[b]
	var l1 := rest_upper.length()
	var l2 := rest_lower.length()
	var root := _pos[a]
	var to := _ik_target[limb] - root
	var dist := clampf(to.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.998)
	var n := to.normalized()
	var pole := _ik_pole[limb]
	var side := pole - n * pole.dot(n)
	side = side.normalized() if side.length_squared() > 0.000001 else n.cross(Vector3.RIGHT).normalized()
	var cos_a := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var upper := n * cos_a + side * sqrt(1.0 - cos_a * cos_a)
	var mid := root + upper * l1
	var lower := (root + n * dist - mid).normalized()
	# knees bend toward the front, elbows toward the back
	var rest_pole := Vector3.FORWARD if limb < 2 else Vector3.BACK
	var d_upper := (_frame_of(upper, side) * _frame_of(rest_upper / l1, rest_pole).inverse()).get_rotation_quaternion()
	var d_lower := (_frame_of(lower, side) * _frame_of(rest_lower / l2, rest_pole).inverse()).get_rotation_quaternion()
	var parent := PARENTS[a]
	var end_local := _delta[b].inverse() * _delta[c]
	_delta[a] = _delta[a].slerp(d_upper, w)
	_delta[b] = _delta[b].slerp(d_lower, w)
	_pos[b] = _pos[parent] + _delta[parent] * (_rest_p[a] - _rest_p[parent]) + _delta[a] * rest_upper
	_pos[c] = _pos[b] + _delta[b] * rest_lower
	var end := _delta[b] * end_local
	if _ik_has_end[limb]:
		end = end.slerp(_ik_end[limb], w)
	_delta[c] = end


func _write() -> void:
	for i in BONES.size():
		var p := PARENTS[i]
		var local: Quaternion
		if p < 0:
			local = _delta[i] * _rest_q[i]
			skeleton.set_bone_pose_position(_idx[i], _pos[i])
		else:
			local = _rest_q[p].inverse() * _delta[p].inverse() * (_delta[i] * face.nod if i == 4 and face else _delta[i]) * _rest_q[i]
		skeleton.set_bone_pose_rotation(_idx[i], local.normalized())
		if (i == 5 or i == 11) and kind.begins_with("ped"):
			_shrug(i)
	if joints:
		joints.apply(skeleton)
	if detail > 0:
		return
	if not _strands.is_empty():
		_swing_strands(_strand_dt)
	if not _swings.is_empty() and update_rate <= 1:
		_swing_bones(_strand_dt)
	if _curls[0] >= 0:
		_close_hands(_strand_dt)


## There is no collar bone in this skeleton: with the arm up, the joint itself goes up and in, or the shoulder folds shut.
func _shrug(i: int) -> void:
	if skeleton.get_bone_parent(_idx[i]) != _idx[2]:
		return
	var side := -1.0 if i == 5 else 1.0
	var up := clampf(((_pos[i + 1] - _pos[i]).normalized().y + 0.3) / 1.1, 0.0, 1.0)
	var lift := _delta[2] * Vector3(-side * 0.022, 0.045, 0.0) * up * (height / 1.8)
	skeleton.set_bone_pose_position(_idx[i], skeleton.get_bone_rest(_idx[i]).origin + _rest_q[2].inverse() * (_delta[2].inverse() * lift))


# ---------------------------------------------------------------- loose parts

func _add_accessories() -> void:
	var k := height / 1.8
	if kind == "hero":
		var strap := _flat(Color(0.015, 0.016, 0.02), 0.5, 0.0)
		var tip := _flat(Color("19b5ff"), 0.4, 0.0, Color("19b5ff"))
		var steel := _flat(Color(0.7, 0.74, 0.8), 0.25, 1.0)
		tip.emission_energy_multiplier = 0.8
		# two webbing tails off the back hem and a wallet chain on the hip
		_strand(0, Vector3(-0.085, 1.0, 0.13) * k, 4, 0.085 * k, 0.034, 0.007, strap, tip)
		_strand(0, Vector3(0.095, 1.0, 0.13) * k, 3, 0.085 * k, 0.034, 0.007, strap, tip)
		_strand(0, Vector3(0.17, 0.99, 0.02) * k, 6, 0.05 * k, 0.016, 0.016, steel, steel)
	elif kind == "rider":
		# she trails colour: long belt ribbons that stream behind the board
		var silk := _flat(Color("5b2496"), 0.6, 0.0, Color("1c0838"))
		silk.cull_mode = BaseMaterial3D.CULL_DISABLED
		var hem := _flat(Color("c79bff"), 0.5, 0.0, Color("a04dff"))
		for side: float in [-1.0, 1.0]:
			_strand(0, Vector3(0.07 * side, 0.99, 0.13) * k, 5, 0.12 * k, 0.045, 0.004, silk, hem)


## The umbrella arm stays up whatever else he does, until he is off his feet: then it is gone.
func _hold_brolly(delta: float) -> void:
	var up := not (_brolly.away or downed or ragdolling or _action in ["dive", "fall", "fall_f", "startle_shield"])
	_brolly_up = move_toward(_brolly_up, 1.0 if up else 0.0, delta * 5.0)
	_brolly.visible = _brolly_up > 0.35
	if _brolly_up <= 0.0:
		_holds[0] = false
		return
	set_ik(ARM_L, Brolly.hold(self), Vector3(-0.3, -1.0, 0.35), smoothstep(0.0, 1.0, _brolly_up))
	_holds[0] = _brolly.visible


## Where a joint is right now, model space.
func solved(i: int) -> Vector3:
	return _pos[i]


## Hats, bags and the class shape: stiff things ride one bone, the rest bends with the trunk.
func _wear() -> void:
	(load("res://ai/gear.gd") as GDScript).call("kit", self) # what the crew carries over its clothes
	if not Outfit.WORN.has(kind) and not outfit.has("crew"):
		return
	for item: Array in Outfit.worn(model_kind if People.has(model_kind) else kind, outfit):
		var mi := MeshInstance3D.new()
		mi.name = "Worn_" + str(item[2])
		mi.mesh = item[1]
		var hold: Node3D = skeleton
		if item[0] == "":
			mi.skin = Outfit.skin(model_kind, skeleton)
		else:
			hold = BoneAttachment3D.new()
			(hold as BoneAttachment3D).bone_name = item[0]
			skeleton.add_child(hold)
			# built in model space around the resting body
			mi.transform = skeleton.get_bone_global_rest(skeleton.find_bone(item[0])).affine_inverse()
			if _head and item[0] == "head":
				mi.transform *= Crew.seat(outfit.crew.body, outfit.crew.head)
		mi.visibility_range_end = 60.0
		if str(item[2]) in Outfit.CLASS_SHAPES:
			mi.set_meta("class_shape", true)
		hold.add_child(mi)
		if mi.skin != null:
			mi.skeleton = mi.get_path_to(skeleton)
		_worn.append(mi)
	if outfit.get("worn", "") == "umbrella":
		_brolly = Brolly.give(self, _seed)
		_brolly.body().visibility_range_end = 70.0
		_brolly.body().set_meta("class_shape", true) # a silhouette: stays at any distance
		_worn.append(_brolly.body())


static func _flat(color: Color, roughness: float, metallic: float, glow: Color = Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	if glow != Color.BLACK:
		m.emission_enabled = true
		m.emission = glow
		m.emission_energy_multiplier = 1.4
	return Characters.wear(m, "")


## `at` is a model-space point in the rest pose; the last segment gets the trim material.
func _strand(bone: int, at: Vector3, segments: int, length: float, width: float, thick: float, mat: Material, trim: Material) -> void:
	var rest := skeleton.get_bone_global_rest(_idx[bone])
	var parts: Array[MeshInstance3D] = []
	for i in segments:
		var box := BoxMesh.new()
		# strands taper a little and end in a narrow band of trim
		box.size = Vector3(width * (1.0 - 0.09 * i), length * 1.1, thick)
		box.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.top_level = true
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(mi)
		parts.append(mi)
		if i == segments - 1:
			var band := BoxMesh.new()
			band.size = Vector3(width * (1.02 - 0.09 * i), 0.022, thick * 1.5)
			band.material = trim
			var edge := MeshInstance3D.new()
			edge.mesh = band
			edge.position.y = -length * 0.55 # +y runs up to the pin: the trim is on the loose end
			mi.add_child(edge)
	_strands.append({"bone": _idx[bone], "offset": rest.affine_inverse() * at, "back": rest.basis.inverse() * Vector3.BACK,
		"side": rest.basis.inverse() * Vector3.RIGHT, "length": length, "parts": parts,
		"now": PackedVector3Array(), "was": PackedVector3Array()})


func _swing_strands(dt: float) -> void:
	if not is_inside_tree() or not skeleton.is_inside_tree():
		return
	var world := skeleton.global_transform
	var step := clampf(dt, 0.001, 0.033)
	for strand in _strands:
		var pose := world * skeleton.get_bone_global_pose(strand.bone)
		var pin: Vector3 = pose * (strand.offset as Vector3)
		var back := (pose.basis * (strand.back as Vector3)).normalized()
		var side := (pose.basis * (strand.side as Vector3)).normalized()
		var parts: Array = strand.parts
		var now: PackedVector3Array = strand.now
		var was: PackedVector3Array = strand.was
		var length: float = strand.length * scale.x
		if now.size() != parts.size() + 1 or now[0].distance_squared_to(pin) > 4.0:
			now.clear()
			for i in parts.size() + 1:
				now.append(pin + Vector3.DOWN * length * i)
			was = now.duplicate()
		# they go where he goes; what the air does to them is its own, gentle push: nine metres a second lifts them by
		# a third of a right angle. Damped against the world instead, they stood out behind him like planks
		var carry := pin - now[0]
		var lift := (-carry / step).limit_length(9.0) * 0.55
		now[0] = pin
		var flutter := sin(Time.get_ticks_msec() * 0.011 + parts.size())
		for i in range(1, now.size()):
			var drift := (now[i] - was[i] - carry) * 0.9
			was[i] = now[i]
			now[i] += carry + drift + (Vector3.DOWN * 9.8 + lift + back * (1.6 + flutter)) * step * step
		for n in 5:
			for i in range(1, now.size()):
				# both ends give, except at the pin: pulling only the lower one along feeds it energy
				var link := now[i] - now[i - 1]
				var pull := link * (1.0 - length / maxf(link.length(), 0.0001))
				if i > 1:
					now[i - 1] += pull * 0.5
					now[i] -= pull * 0.5
				else:
					now[i] -= pull
				# never swing forward through the body
				var depth := (now[i] - pin).dot(back)
				if depth < -0.01:
					now[i] -= back * (depth + 0.01)
		for i in parts.size():
			var down := now[i] - now[i + 1]
			if down.length_squared() < 0.000001:
				continue
			down = down.normalized()
			var across := side - down * side.dot(down)
			across = across.normalized() if across.length_squared() > 0.000001 else down.cross(back).normalized()
			var mi: MeshInstance3D = parts[i]
			mi.global_transform = Transform3D(Basis(across, down, across.cross(down)), (now[i] + now[i + 1]) * 0.5)
		strand.now = now
		strand.was = was


# ---------------------------------------------------------------- autonomous animation

func _process(delta: float) -> void:
	if manual and face:
		face.step(delta) # whoever poses the hero does not have to think of it
	if manual or skeleton == null:
		return
	_frame += 1
	_accum += delta
	var rate := update_rate
	_visible_now = true
	var cam := get_viewport().get_camera_3d() if kind != "hero" else null
	if cam:
		var seen := cam.global_transform.affine_inverse() * (global_position + Vector3.UP)
		var depth := -seen.z
		# outside a generous view cone: keep time, skip the body
		_visible_now = ragdolling or (depth > -2.0 and absf(seen.x) < maxf(depth, 0.0) * 1.7 + 2.5 and absf(seen.y) < maxf(depth, 0.0) * 1.2 + 3.0)
		var far := seen.length_squared()
		set_detail(2 if cheap else detail_for(sqrt(far)))
		if _bought_face and detail == 0 and _mesh: # within a few paces the decimated mesh shows in shoulders and faces
			var fine := 2.0 if far < 64.0 else 0.7
			if not is_equal_approx(_mesh.lod_bias, fine):
				_mesh.lod_bias = fine
				if _head:
					_head.lod_bias = fine
		if cheap and _mesh:
			_mesh.lod_bias = 0.8 * (0.7 if _bought_face else 1.0) # coarser than that and sleeves open up
		if cheap:
			rate = maxi(rate, 3)
		# past eighteen metres of street thirty poses a second are all he can be told by, past thirty twenty, and
		# half a hundred metres off he is a finger high and ten will do
		if far > 45.0 * 45.0:
			rate = maxi(rate, 6)
		elif far > 30.0 * 30.0:
			rate = maxi(rate, 3)
		elif far > DETAIL[0] * DETAIL[0]:
			rate = maxi(rate, 2)
		if not _visible_now:
			rate = 8
	if rate > 1 and (_frame + _seed) % rate != 0:
		return
	advance(_accum, _visible_now)
	_accum = 0.0


## One animation step. _process calls this; tests and tools may too. `posed` false only keeps
## time (actions still end and report their events) for bodies nobody can see.
func advance(delta: float, posed: bool = true) -> void:
	if skeleton == null:
		return
	_clock += delta
	_loco_age += delta
	if face:
		face.step(delta)
	if _loco_age > 0.25:
		# the owner stopped walking us: do not march on the spot
		_speed = 0.0
	var captured := not manual and kind != "hero"
	if captured and not _base_done:
		_load_base()
	_speed_s = move_toward(_speed_s, _speed, delta * 9.0)
	if ragdolling:
		_fly(delta)
	if _action != "":
		_tick_action(delta)
	var based := captured and not _base.is_empty()
	if posed and detail == 0 and _bought_face:
		People.live(self, delta)
	if not posed:
		_blend_next = false
		_fresh = true
		return
	if captured:
		_measure(delta)
		_limp = 0.0
		_dip = 0.0
		for i in 2:
			_stagger[i] = Vector3.ZERO
			_heel[i] = 0.0
	clear_target()
	if based:
		_base_pose(delta)
	else:
		add_pose(Poses.IDLE, 1.0)
		var sway := sin(_clock * 0.37) * 6.0 + sin(_clock * 0.91) * 3.0
		add_rotation(4, Vector3(0, sway, 0))
		add_rotation(5, Vector3(sin(_clock * 1.3) * 2.5, 0, sin(_clock * 1.9) * 1.5))
		add_rotation(11, Vector3(sin(_clock * 1.1 + 2.0) * 2.5, 0, sin(_clock * 1.9) * 1.5))
	# breathing rides on top of everything
	var breath := sin(_clock * 1.9 * _pace)
	add_rotation(2, Vector3(breath * 1.4, 0, 0))
	add_rotation(4, Vector3(-breath * 0.8, 0, 0))
	var plant := based and sits.is_empty()
	if ragdolling and _clip.is_empty():
		_ragdoll_pose()
		plant = false
	else:
		if not based and not ragdolling:
			_stand_and_walk()
		var shown := "ride_npc" if _pose_name == "ride" and kind != "hero" else _pose_name
		if shown != "" and Poses.LIBRARY.has(shown):
			add_pose(Poses.LIBRARY[shown], _pose_blend)
		if _action != "":
			if _clip.is_empty():
				_apply_keys()
				plant = plant and _data.plant and not _data.has("steps")
			else:
				_apply_clip()
				plant = plant and not downed and bool(_spec.get("plant", true))
		elif downed:
			add_pose(Poses.ACTIONS.fall.keys.back()[1], 1.0)
			_ik_weight[LEG_L] = 0.0
			_ik_weight[LEG_R] = 0.0
		plant = plant and not downed
		if based and kind.begins_with("ped"):
			_stand_about(delta)
		_apply_look(delta)
		if _brolly:
			_hold_brolly(delta)
		if _action != "" and _clip.is_empty() and _data.has("steps"):
			_step_feet(delta, _data.has("hop"))
		else:
			_feet_live = false
	if based or not _clip.is_empty():
		_solve_direct(delta, plant)
	else:
		quickness = float(_data.get("quick", 1.0)) if _action != "" else 1.0
		_fresh = false
		solve(delta)


## Action clocks: looping, holding, chaining and ending, plus the clip's events.
func _tick_action(delta: float) -> void:
	var before := _action_t
	_action_t += delta
	# standing idles end the moment the character walks off; overlays carry on
	if _speed > 0.3 and _spec.get("idle", _data.get("idle", false)) and not (_spec.get("overlay", false) and not _clip.is_empty()):
		_end_action("")
		return
	if not _clip.is_empty():
		var rate := _rate
		if ragdolling and global_position.y > _rag_floor + 0.05 and _clip_t >= float(_clip.ground) - 0.1:
			rate = 0.0 ## hang just short of the floor until the body gets there
		var from := _clip_t
		_clip_t += delta * rate
		var events: Dictionary = _clip.events
		for key: String in events:
			var at := float(events[key])
			if at > from and at <= _clip_t:
				anim_event.emit(key)
	elif _spec.has("hit"):
		if before < float(_spec.hit) and _action_t >= float(_spec.hit):
			anim_event.emit("hit")
	var dur := _duration()
	if _action_t >= dur:
		if _spec.get("loop", _data.get("loop", false)):
			_action_t = fmod(_action_t, dur)
		elif _spec.get("hold", _data.get("hold", false)):
			_action_t = dur
		else:
			_end_action(_data.get("then", ""))


func _end_action(follow: String) -> void:
	_blend_next = true
	if follow == "":
		_action = ""
		_clip = {}
		return
	_begin(follow, Poses.CLIPS.get(follow, {}), Poses.ACTIONS[follow])


func _apply_keys() -> void:
	if not _data.plant:
		var w := smoothstep(0.0, 0.2, _action_t)
		_ik_weight[LEG_L] *= 1.0 - w
		_ik_weight[LEG_R] *= 1.0 - w
	apply_track(_data.keys, minf(_action_t, float(_data.dur)))


func _cycle_length() -> float:
	return clampf(1.0 + 0.34 * _speed, 1.1, 3.2) * height / 1.8


func _stand_and_walk() -> void:
	var move := smoothstep(0.05, 0.7, _speed)
	var run := smoothstep(2.2, 4.2, _speed)
	var stance := lerpf(0.62, 0.36, run)
	var half := _cycle_length() * stance * 0.5 * move
	var lift := lerpf(0.11, 0.3, run) * move
	var reach := leg_length()
	var drop := 0.015 + move * minf((reach - sqrt(maxf(reach * reach - half * half, 0.01))) * 0.55, 0.12)
	# walking bobs up over the planted foot, running sinks onto it
	var bob := cos((_phase - stance * 0.5) * TAU * 2.0) * lerpf(0.024, -0.05, run) * move
	add_hips(Vector3(sin((_phase - stance * 0.5) * TAU) * 0.022 * move * (1.0 - run), -drop + bob, 0.0))
	var swing := cos(_phase * TAU)
	if move > 0.0 and run_style == 1:
		# the charger: hunched, elbows out, head low
		add_rotation(1, Vector3(-16.0 * run, 0, 0))
		add_rotation(4, Vector3(14.0 * run, 0, 0))
		add_rotation(5, Vector3(-14.0 * run, 0, 30.0 * run))
		add_rotation(11, Vector3(-14.0 * run, 0, 30.0 * run))
	if move > 0.0:
		add_rotation(0, Vector3(-4.0 * run, -swing * 6.0 * move, 0))
		add_rotation(1, Vector3(-4.0 * move - 10.0 * run, swing * 5.0 * move, 0))
		add_rotation(2, Vector3(-2.0 * run, swing * 8.0 * move, 0))
		add_rotation(4, Vector3(8.0 * run, -swing * 6.0 * move, 0))
		var amp := lerpf(22.0, 48.0, run) * move
		add_rotation(5, Vector3(-swing * amp, 0, 4.0 * run))
		add_rotation(11, Vector3(swing * amp, 0, 4.0 * run))
		add_rotation(6, Vector3(8.0 * move + 70.0 * run - swing * 12.0 * move, 0, 0))
		add_rotation(12, Vector3(8.0 * move + 70.0 * run + swing * 12.0 * move, 0, 0))
	for limb in 2:
		var ankle := 10 if limb == LEG_L else 16
		var p := fposmod(_phase + (0.0 if limb == LEG_L else 0.5), 1.0)
		var target := _rest_p[ankle]
		target.x *= lerpf(1.0, 0.65, move)
		var pitch := 0.0
		if p < stance:
			var k := p / stance
			target.z += lerpf(-half, half, k)
			pitch = (maxf(0.0, 0.25 - k) * 70.0 - maxf(0.0, k - 0.7) * 90.0) * move
		else:
			var k := (p - stance) / (1.0 - stance)
			target.z += lerpf(half, -half, smoothstep(0.0, 1.0, k))
			target.y += sin(k * PI) * lift + sin(k * PI) * run * 0.08
			pitch = lerpf(-27.0 - 30.0 * run, 17.0, k) * move
		# keep the toe out of the floor when the foot is pitched down
		target.y += maxf(0.0, -sin(deg_to_rad(pitch))) * 0.14
		set_ik(limb, target, Vector3(_rest_p[ankle].x * 0.8, 0.0, -1.0), 1.0)
		set_ik_end(limb, Quaternion(Vector3.RIGHT, deg_to_rad(pitch)))


## Apply a [[time, pose], ...] track. An empty pose means "whatever is underneath".
func apply_track(keys: Array, time: float) -> void:
	var i := 0
	while i < keys.size() - 2 and time > float(keys[i + 1][0]):
		i += 1
	var from: Dictionary = keys[i][1]
	var to: Dictionary = keys[i + 1][1]
	var k := smoothstep(float(keys[i][0]), float(keys[i + 1][0]), time)
	for key: String in from:
		if not to.has(key):
			add_pose_bone(key, from[key], 1.0 - k)
	for key: String in to:
		var b := BONES.find(key)
		if key == "_hips":
			var start: Vector3 = from[key] * (height / 1.8) if from.has(key) else _hips_tgt
			_hips_tgt = start.lerp(to[key] * (height / 1.8), k)
		else:
			var start_q: Quaternion = pose_quat(b, from[key]) if from.has(key) else _tgt[b]
			_tgt[b] = start_q.slerp(pose_quat(b, to[key]), k)


func add_pose_bone(key: String, value: Vector3, weight: float) -> void:
	if key == "_hips":
		_hips_tgt = _hips_tgt.lerp(value * (height / 1.8), weight)
		return
	var i := BONES.find(key)
	_tgt[i] = _tgt[i].slerp(pose_quat(i, value), weight)


## How people stand: what his hands do [left, right]. Every other one has his weight on the other leg.
const RESTS: Array = [["", ""], ["", "hip"], ["cross", "cross"], ["front", "front"], ["back", "back"], ["pocket", "pocket"], ["hip", "hip"], ["", "elbow"], ["cross", "chin"], ["pocket", ""]]

## Nobody stands to attention: the weight goes from one leg to the other, the shoulders tilt against the hips, the head
## wanders, and the hands have a place of their own. Only while he stands and has nothing else to do.
func _stand_about(delta: float) -> void:
	var idle := _action == "" and not downed and not ragdolling and _pose_name == ""
	_stance_w = move_toward(_stance_w, 1.0 if idle and _speed_s < 0.1 else 0.0, delta * (1.6 if idle else 5.0))
	var w := smoothstep(0.0, 1.0, _stance_w)
	_shown = move_toward(_shown, 1.0 if shows and idle else 0.0, delta * 4.0)
	if _shown > 0.0:
		set_ik(ARM_L + 1, _rest_p[2] + _hips_tgt + Vector3(0.11, -0.05 + 0.006 * sin(_phase * TAU * 2.0), -0.27) * (height / 1.8), Vector3(0.45, -1.0, 0.4), smoothstep(0.0, 1.0, _shown))
	_arms_down = move_toward(_arms_down, 1.0 if idle else 0.0, delta * 4.0)
	if _arms_down > 0.0 and detail < 2:
		_let_arms_hang(smoothstep(0.0, 1.0, _arms_down))
	# only while he does nothing: under a captured move the shifted hips drag its planted feet. And square on both while he turns,
	# or the weighted stance picks the wrong foot to step round with
	var body := w * (1.0 - smoothstep(0.15, 0.7, absf(_turn)))
	if body <= 0.001 or detail > 1: # nobody sees it from 34 metres on
		return
	var rest := stand_as if stand_as >= 0 else posmod(_seed * 5 + _seed / 8, RESTS.size())
	# he stays on one leg for a long while and changes over in a second or so
	var period := 17.0 + 9.0 * fposmod(_seed * 0.618, 1.0)
	var on := (1.0 if rest % 2 == 0 else -1.0) * clampf(7.0 * sin(_clock * TAU / period + 1.0 + fposmod(_seed * 0.317, 1.0)), -1.0, 1.0)
	var leg := (on + 0.12 * sin(_clock * 0.9 + _seed)) * body
	add_hips(Vector3(0.052 * leg, -0.018 * absf(leg), 0.0) * (height / 1.8))
	add_rotation(0, Vector3(0, leg * 5.0, leg * 7.0))
	add_rotation(1, Vector3(0, -leg * 3.5, -leg * 7.5))
	add_rotation(2, Vector3(0, -leg * 2.5, -leg * 4.5))
	var glance := sin(_clock * 0.31 + _seed) * sin(_clock * 0.173 + _seed * 2.0)
	add_rotation(4, Vector3((2.0 if _bought_face else -3.0) - 5.0 * sin(_clock * 0.21 + _seed), signf(glance) * smoothstep(0.2, 0.55, absf(glance)) * 34.0, leg * 3.0) * body * (1.0 - _look_weight))
	if w <= 0.001 or drum_w > 0.0:
		return
	var hands: Array = RESTS[rest]
	if hands.has("pocket") and model_kind in People.NO_POCKETS:
		hands = ["", ""]
	var trunk: Dictionary = Outfit.fit(model_kind).get("torso", {})
	if trunk.is_empty():
		return
	var low: Dictionary = trunk.low
	var mid: Dictionary = trunk.mid
	var hip := _rest_p[0].y
	for side in 2:
		if side == 0 and _brolly and _brolly.visible:
			continue
		if _holds[side]:
			continue
		var s := -1.0 if side == 0 else 1.0
		var at := Vector3.ZERO
		var pole := Vector3(s * 0.8, 0.0, 0.7)
		match hands[side]:
			"pocket":
				at = Vector3(s * float(low.w) * 0.80, hip + 0.035, lerpf(float(low.front), float(low.back), 0.30))
				pole = Vector3(s * 0.55, 0.0, 1.0)
			"hip":
				at = Vector3(s * (float(low.w) + 0.015), hip + 0.10, lerpf(float(low.front), float(low.back), 0.42))
				pole = Vector3(s, 0.0, 0.35)
			"front":
				at = Vector3(s * 0.045, hip + 0.0, float(low.front) - 0.045)
				pole = Vector3(s, 0.0, 0.5)
			"back":
				at = Vector3(s * 0.05, hip + 0.07, float(low.back) + 0.04)
				pole = Vector3(s * 0.7, 0.0, 0.9)
			"strap":
				at = Vector3(s * 0.10, float(mid.y) + 0.07, float(mid.front) - 0.05)
				pole = Vector3(s * 0.7, -0.6, 0.3)
			"cross": # each hand to the other side of his ribs, one forearm over the other
				at = Vector3(-s * 0.11, float(mid.y) - 0.03 + 0.04 * side, float(mid.front) - 0.05 - 0.02 * side)
				pole = Vector3(s, -0.7, 0.1)
			"elbow": # across the small of his front, holding the other arm
				at = Vector3(-s * (float(low.w) + 0.02), hip + 0.17, float(low.front) - 0.015)
				pole = Vector3(s, -0.2, 0.7)
			"chin":
				at = Vector3(s * 0.025, _rest_p[4].y - 0.05, float(mid.front) - 0.035)
				pole = Vector3(s * 0.35, -1.0, -0.1)
			_:
				continue
		set_ik(ARM_L + side, at + _hips_tgt, pole, w)


## The clips were captured with the arms held off a suit full of markers. In a coat they hang beside the body.
func _let_arms_hang(w: float) -> void:
	for n in 2:
		var s := -1.0 if n == 0 else 1.0
		var arm := 5 if n == 0 else 11
		var dir := _tgt[arm] * Vector3(s * 0.13, -1.0, 0.0).normalized() # as the chest sees it
		var most := deg_to_rad(9.0)
		var out := asin(clampf(dir.x * s, -1.0, 1.0))
		if out <= most:
			continue
		out = lerpf(out, most, w)
		var flat := Vector2(dir.y, dir.z).normalized() * cos(out)
		_tgt[arm] = Quaternion(dir, Vector3(s * sin(out), flat.x, flat.y)) * _tgt[arm]
		# and the forearms do not point away from him either
		var fore := _tgt[arm + 1] * Vector3(s * 0.05, -1.0, -0.07).normalized()
		if fore.x * s > 0.12:
			var in_ := Vector3(s * 0.12, fore.y, fore.z).normalized()
			_tgt[arm + 1] = Quaternion.IDENTITY.slerp(Quaternion(fore, in_), w) * _tgt[arm + 1]


func _apply_look(delta: float) -> void:
	var want := 1.0 if _look_on and not downed else 0.0
	_look_weight = move_toward(_look_weight, want, delta * 3.0)
	if _look_weight <= 0.0 or not is_inside_tree():
		return
	var local := to_local(_look) / _build_scale - _pos[4]
	var yaw := atan2(-local.x, -local.z)
	var pitch := atan2(local.y, Vector2(local.x, local.z).length())
	if absf(yaw) > 2.4:
		yaw = 0.0
		pitch = 0.0
	if kind.begins_with("ped"): # where the clip and his boredom turned his head does not count now: he looks at somebody
		_tgt[3] = _tgt[3].slerp(_tgt[2], 0.7 * _look_weight)
		_tgt[4] = _tgt[4].slerp(_tgt[2], 0.8 * _look_weight)
		var facing := _tgt[4] * Vector3.FORWARD
		yaw -= atan2(-facing.x, -facing.z)
		# a head has weight: it comes round after what it follows, everybody's at a speed of its own
		var k := 1.0 - exp(-(4.5 + 1.0 * (_seed % 5)) * delta)
		_look_turn = _look_turn.lerp(Vector2(clampf(yaw, -1.3, 1.3), clampf(pitch, -0.6, 0.75)), k)
		yaw = _look_turn.x
		pitch = _look_turn.y
	yaw = rad_to_deg(clampf(yaw, -1.3, 1.3)) * _look_weight
	pitch = rad_to_deg(clampf(pitch, -0.6, 0.75 if kind.begins_with("ped") else 0.6)) * _look_weight
	add_rotation(2, Vector3(0, yaw * 0.15, 0))
	add_rotation(3, Vector3(pitch * 0.4, yaw * 0.35, 0))
	add_rotation(4, Vector3(pitch * 0.6, yaw * 0.45, 0))


## Ballistics of a launched body; the pose comes from the fall clip or the procedural tumble.
func _fly(delta: float) -> void:
	var airborne := global_position.y > _rag_floor + 0.001 or _rag_vel.y > 0.0
	if airborne:
		_rag_vel.y -= 16.0 * delta
		global_position += _rag_vel * delta
		_rag_angle += _rag_spin * delta
		if global_position.y <= _rag_floor:
			global_position.y = _rag_floor
			if _rag_vel.y < -6.0 and _clip.is_empty():
				_rag_vel = Vector3(_rag_vel.x * 0.4, -_rag_vel.y * 0.25, _rag_vel.z * 0.4)
				global_position.y += 0.002
			else:
				_rag_vel = Vector3.ZERO
				_rag_angle = fposmod(_rag_angle, TAU)
				_rate = 1.3
	elif _clip.is_empty():
		_rag_angle = lerp_angle(_rag_angle, PI * 0.5, 1.0 - exp(-12.0 * delta))
		if absf(angle_difference(_rag_angle, PI * 0.5)) < 0.03:
			ragdolling = false
	elif _clip_t >= float(_clip.length) * 0.9:
		ragdolling = false


func _ragdoll_pose() -> void:
	if global_position.y > _rag_floor + 0.001 or _rag_vel.y > 0.0:
		add_pose(Poses.LIBRARY.bail, 1.0)
		var t := _clock * 11.0
		add_rotation(5, Vector3(sin(t) * 40.0, 0, cos(t * 0.8) * 25.0))
		add_rotation(11, Vector3(cos(t * 1.1) * 40.0, 0, sin(t * 0.9) * 25.0))
		add_rotation(8, Vector3(sin(t * 0.7) * 30.0, 0, 0))
		add_rotation(14, Vector3(cos(t * 0.6) * 30.0, 0, 0))
		# tumble about the hips; knocked backwards relative to the way the body faces
		add_rotation(0, Vector3(rad_to_deg(_rag_angle), 0, 0))
	else:
		add_pose(Poses.LIBRARY.sprawl, 1.0)
		add_rotation(0, Vector3(rad_to_deg(_rag_angle), 0, 0))
		add_hips(Vector3(0, -(_rest_p[0].y - 0.15), 0))


# ---------------------------------------------------------------- mocap layer

static func _source() -> Object:
	if mocap_source == null and ResourceLoader.exists(MOCAP_SCRIPT):
		var script: GDScript = load(MOCAP_SCRIPT)
		if script and script.can_instantiate():
			mocap_source = script
	return mocap_source


## A clip resampled once into bone-local frames in our bone order, plus its gait. {} if missing.
static func _baked(id: String) -> Dictionary:
	if _bank.has(id):
		return _bank[id]
	var source := _source()
	if source == null or not source.call("has", id):
		return {}
	var clip: Object = source.call("clip", id)
	if clip == null:
		return {}
	var length: float = clip.get("length")
	var loop: bool = clip.get("loop")
	var events: Dictionary = clip.get("events")
	var frames := maxi(2, roundi(length * 30.0) + (0 if loop else 1))
	var step := length / (frames if loop else frames - 1)
	var q: Array[Quaternion] = []
	q.resize(frames * 17)
	var hips := PackedVector3Array()
	hips.resize(frames)
	var raw: Array[Quaternion] = []
	raw.resize(17)
	var model: Array[Quaternion] = []
	model.resize(17)
	var travel := 0.0
	var moves := clip.has_method("root_speed")
	for f in frames:
		hips[f] = clip.call("sample", f * step, raw)
		for c in 17:
			model[FROM_CLIP[c]] = raw[c]
		q[f * 17] = model[0]
		for i in range(1, 17):
			q[f * 17 + i] = model[PARENTS[i]].inverse() * model[i]
		if moves:
			var v: Vector3 = clip.call("root_speed", f * step)
			travel += Vector2(v.x, v.z).length()
	var standing := id.begins_with("idle") or id.begins_with("wait")
	var crooked := false
	if standing or id.begins_with("walk") or id.begins_with("run_"):
		crooked = _square_up(q, hips, frames)
	if standing:
		_stand_up(q, hips, frames)
	if id.begins_with("run_") and not id.begins_with("run_stop"):
		_run_arms(q, frames)
	# gait: a stride starts when the left foot lands; count the left leg's swings to find its length
	var lo := 9.0
	var hi := -9.0
	for f in frames:
		var d := q[f * 17 + 8].x - q[f * 17 + 14].x
		lo = minf(lo, d)
		hi = maxf(hi, d)
	var mid := (lo + hi) * 0.5
	var band := (hi - lo) * 0.2
	var cycles := 0
	var first := -1.0
	var low := q[(frames - 1) * 17 + 8].x - q[(frames - 1) * 17 + 14].x < mid
	for f in frames:
		var d := q[f * 17 + 8].x - q[f * 17 + 14].x
		if low and d > mid + band:
			low = false
			cycles += 1
			if first < 0.0:
				first = f * step
		elif d < mid - band:
			low = true
	cycles = maxi(1, cycles)
	var period := length / cycles
	var zero: float = events.get("plant_l", events.get("plant_r", -1.0) - period * 0.5 if events.has("plant_r") else maxf(first, 0.0) + period * 0.25)
	# when a falling body reaches the floor
	var deepest := 0.0
	for f in frames:
		deepest = minf(deepest, hips[f].y)
	var ground := length
	for f in frames:
		if hips[f].y <= deepest * 0.85:
			ground = f * step
			break
	# where a fall really starts: the first lean or drop, not the standing lead-in
	var onset := 0.0
	for f in frames:
		if (q[f * 17] * q[f * 17 + 1] * Vector3.UP).y < 0.92 or hips[f].y < -0.12:
			onset = maxf(0.0, f * step - 0.1)
			break
	# the punching side: whose arm reaches further ahead at the blow
	var strike := 0.0
	if events.has("hit"):
		var f := clampi(roundi(float(events.hit) / step), 0, frames - 1) * 17
		var chest := q[f] * q[f + 1] * q[f + 2]
		var reach: Array[float] = []
		for a: int in [5, 11]:
			var upper := chest * q[f + a]
			reach.append((upper * Vector3.DOWN + upper * q[f + a + 1] * Vector3.DOWN).z)
		strike = -1.0 if reach[0] < reach[1] else 1.0
	for key: String in ["ground", "land", "impact"]:
		if events.has(key):
			ground = events[key]
	var baked := {"id": id, "q": q, "hips": hips, "frames": frames, "length": length, "loop": loop, "events": events,
		"rate": 1.0 / step, "speed": travel / frames, "cycles": cycles, "period": period, "zero": zero, "ground": ground,
		"onset": onset, "crooked": crooked, "strike": strike}
	_bank[id] = baked
	return baked


## Takes wander: turn each so that on average it faces where the actor faces. True when it swings
## so far either side of that (a turning walk) that it cannot be used to walk in a straight line.
static func _square_up(q: Array[Quaternion], hips: PackedVector3Array, frames: int) -> bool:
	var sum := Vector3.ZERO
	for f in frames:
		sum += q[f * 17] * Vector3.RIGHT
	var yaw := atan2(-sum.z, sum.x)
	var undo := Quaternion(Vector3.UP, -yaw)
	var worst := 0.0
	for f in frames:
		q[f * 17] = undo * q[f * 17]
		hips[f] = undo * hips[f]
		var right := q[f * 17] * Vector3.RIGHT
		worst = maxf(worst, absf(atan2(-right.z, right.x)))
	return worst > 0.6


## Many "standing" takes are crouched, ready-for-anything stances: a whole street of them reads
## as a fight about to start. Ease the bend out and keep every bit of the movement.
static func _stand_up(q: Array[Quaternion], hips: PackedVector3Array, frames: int) -> void:
	var knees := 0.0
	var back := 0.0
	for f in frames:
		knees += q[f * 17 + 9].get_angle() + q[f * 17 + 15].get_angle()
		back += (q[f * 17] * q[f * 17 + 1] * q[f * 17 + 2]).get_euler().x
	knees /= frames * 2.0
	back /= float(frames)
	var keep_leg := clampf(0.16 / maxf(knees, 0.01), 0.25, 1.0)
	var lean := minf(0.0, back + 0.09) ## forward pitch beyond a relaxed 5 degrees
	if keep_leg >= 1.0 and lean >= 0.0:
		return
	var undo := Quaternion(Vector3.RIGHT, -lean / 3.0)
	for f in frames:
		for i: int in [8, 9, 10, 14, 15, 16]:
			q[f * 17 + i] = Quaternion.IDENTITY.slerp(q[f * 17 + i], keep_leg)
		for i in 3:
			q[f * 17 + i] = undo * q[f * 17 + i]
		# the head was counter-tilted to see ahead
		q[f * 17 + 4] = undo.inverse() * q[f * 17 + 4]
		hips[f].y *= keep_leg * keep_leg


## The captured joggers run with their hands tucked up under the chin. Keep their timing, but open the
## elbows to about ninety degrees and let the arms drive from the shoulder, hip to chest.
static func _run_arms(q: Array[Quaternion], frames: int) -> void:
	for a: int in [5, 11]:
		var side := -1.0 if a == 5 else 1.0
		var pitch := PackedFloat32Array()
		var mean := 0.0
		for f in frames:
			var d := q[f * 17 + a] * Vector3.DOWN
			pitch.append(atan2(-d.z, maxf(-d.y, 0.05)))
			mean += pitch[f] / frames
		var span := 0.0
		for f in frames:
			span = maxf(span, absf(pitch[f] - mean))
		for f in frames:
			var drive := (pitch[f] - mean) / maxf(span, 0.05) # -1 elbow back, 1 elbow forward
			var upper := Quaternion.from_euler(Vector3(-0.12 + drive * 0.72, -side * 0.12, side * 0.16))
			var fore := Quaternion.from_euler(Vector3(1.42 + drive * 0.3, side * 0.22, 0.0))
			q[f * 17 + a] = q[f * 17 + a].slerp(upper, 0.85)
			q[f * 17 + a + 1] = q[f * 17 + a + 1].slerp(fore, 0.9)
			q[f * 17 + a + 2] = Quaternion.IDENTITY.slerp(q[f * 17 + a + 2], 0.25)


func _graft(upper: Dictionary, legs: Dictionary) -> Dictionary:
	var key := "%s+legs" % upper.id
	if _bank.has(key):
		return _bank[key]
	var mixed := legs.duplicate()
	var q: Array[Quaternion] = (legs.q as Array[Quaternion]).duplicate()
	var own: Array[Quaternion] = []
	own.resize(17)
	for f in int(legs.frames):
		var phase := fposmod((f / float(legs.rate) - float(legs.zero)) / float(legs.period), 1.0)
		_sample(upper, float(upper.zero) + phase * float(upper.period), own)
		for i: int in [1, 2, 3, 4, 5, 6, 7, 11, 12, 13]:
			q[f * 17 + i] = own[i]
	mixed.q = q
	_bank[key] = mixed
	return mixed


func _sample(baked: Dictionary, time: float, out: Array[Quaternion]) -> Vector3:
	var frames: int = baked.frames
	var t: float = time * float(baked.rate)
	var i: int
	var j: int
	if baked.loop:
		t = fposmod(t, float(frames))
		i = int(t) % frames
		j = (i + 1) % frames
	else:
		t = clampf(t, 0.0, frames - 1.0)
		i = int(t)
		j = mini(i + 1, frames - 1)
	var w := t - floorf(t)
	var q: Array[Quaternion] = baked.q
	var a := i * 17
	var b := j * 17
	for n in 17:
		out[n] = q[a + n].slerp(q[b + n], w)
	var hips: PackedVector3Array = baked.hips
	return hips[i].lerp(hips[j], w)


## This person's pick from a family of clips; mirrored variants double the choice.
func _pick(ids: PackedStringArray, offset: int) -> Dictionary:
	var source := _source()
	if source == null:
		return {}
	var have := PackedStringArray()
	for id in ids:
		if not source.call("has", id) or (id.begins_with("walk") and _baked(id).get("crooked", true)):
			continue
		if not ((id.begins_with("idle") or id.begins_with("wait")) and _slant(_baked(id)) > 0.25):
			have.append(id)
	if have.is_empty():
		return {}
	var n := posmod(_seed + offset, have.size() * 2)
	var baked: Dictionary = _baked(have[n % have.size()] + ("_m" if n >= have.size() else ""))
	return baked if not baked.is_empty() else _baked(have[n % have.size()])


## How far (metres) the chest ever hangs to one side of the feet: takes that prop themselves on
## something that is not there cannot be used to stand with. Measured once per clip, on first load.
func _slant(baked: Dictionary) -> float:
	if baked.is_empty():
		return INF
	if not baked.has("slant"):
		var q: Array[Quaternion] = baked.q
		var hips: PackedVector3Array = baked.hips
		var worst := 0.0
		for f in range(0, int(baked.frames), 3):
			for i in 17:
				_cur[i] = q[f * 17 + i]
			_hips_off = hips[f]
			_fk()
			var over := _pos[2] - (_pos[10] + _pos[16]) * 0.5
			worst = maxf(worst, Vector2(over.x, over.z).length())
		for i in 17:
			_cur[i] = Quaternion()
		_hips_off = Vector3.ZERO
		baked.slant = worst
	return baked.slant


func _load_base() -> void:
	_base_done = true
	_base.clear()
	for set_: Array in [[READY if kind in ON_GUARD else IDLES, 0], [WALKS, 1], [RUNS, 2]]:
		var baked := _pick(set_[0], set_[1])
		if baked.is_empty():
			_base.clear()
			return
		_base.append(baked)
	# strolls captured at half a metre a second would scurry at street pace: keep this person's
	# torso and arms and give them the legs of a take that really covers ground
	var stride := _baked("walk_a")
	if not stride.is_empty() and float(_base[1].speed) < 0.85 and float(stride.speed) >= 0.85:
		_base[1] = _graft(_base[1], stride)


func _action_clip(action: String, spec: Dictionary) -> Dictionary:
	if manual or kind == "hero" or not spec.has("clips"):
		return {}
	var source := _source()
	if source == null:
		return {}
	var have := PackedStringArray()
	for id: String in spec.clips:
		# falls and get-ups follow the direction he went over
		if (action == "fall" or action == "tumble") and _fell != "side" and id != "fall_" + _fell and source.call("has", "fall_" + _fell):
			continue
		if action == "getup" and id != "getup_" + ("front" if _fell == "front" else "back") and source.call("has", "getup_" + ("front" if _fell == "front" else "back")):
			continue
		if source.call("has", id):
			have.append(id)
	if have.is_empty():
		return {}
	var id := have[posmod(_seed + _combo, have.size())]
	if action == "fall" or action == "tumble":
		_fell = id.trim_prefix("fall_")
	return _baked(id)


## World motion of this body: turn rate, acceleration and which way the legs should point.
func _measure(delta: float) -> void:
	if delta <= 0.0 or not is_inside_tree():
		return
	_xf = _space()
	var yaw := atan2(_xf.basis.z.x, _xf.basis.z.z)
	var moved := _xf.origin - _last_at if _last_at.is_finite() else Vector3.ZERO
	var jumped := moved.length_squared() > 4.0
	if jumped or not _last_at.is_finite():
		moved = Vector3.ZERO
		_last_yaw = yaw
		_drift = Vector3.ZERO
		_lock_w[0] = 0.0
		_lock_w[1] = 0.0
		_locked[0] = false
		_locked[1] = false
	var k := minf(1.0, delta * 8.0)
	_turn = lerpf(_turn, angle_difference(_last_yaw, yaw) / delta, k)
	var was := Vector2(_drift.x, _drift.z).length()
	_drift = _drift.lerp(moved / delta, k)
	_accel = lerpf(_accel, (Vector2(_drift.x, _drift.z).length() - was) / delta, k)
	_last_yaw = yaw
	_last_at = _xf.origin
	var local := _xf.basis.inverse() * Vector3(_drift.x, 0.0, _drift.z)
	var angle := 0.0
	_backward = false
	if local.length_squared() > 0.25 and _speed > 0.3:
		angle = atan2(-local.x, -local.z)
		if absf(angle) > 1.75:
			_backward = true
			angle -= PI * signf(angle)
	_heading = lerp_angle(_heading, clampf(angle, -1.0, 1.0), minf(1.0, delta * 8.0))


## Locomotion blend space: idle, walk and run, strides locked together and matched to the ground speed.
func _base_pose(delta: float) -> void:
	if not sits.is_empty():
		_hips_tgt = _sample(sits, _clock, _sa) * (height / 1.8)
		for i in 17:
			_tgt[i] = _sa[i]
		return
	var idle: Dictionary = _base[0]
	var walk: Dictionary = _base[1]
	var run: Dictionary = _base[2]
	_w_move = smoothstep(0.05, 0.6, _speed_s)
	_w_run = smoothstep(2.2, 3.8, _speed_s)
	var size := height / 1.8 * scale.y * _build_scale.y
	var long := scale.z * _build_scale.z # a broad build is a long stride too: the ground is crossed along z
	var walk_len := _own_speed() * float(walk.period)
	# faster than his legs go at their briskest (he overtakes somebody): longer steps, not quicker ones
	walk_len = maxf(walk_len, _speed_s / long / float(CADENCE[1]) * float(walk.period))
	var run_len := (float(run.speed) if float(run.speed) > 1.0 else 4.2) * float(run.period)
	_stride = lerpf(walk_len * long, run_len * size, _w_run)
	if _speed_s > 0.05:
		var before := _phase
		var next := _phase + delta * _speed_s / maxf(_stride, 0.3) * (-1.0 if _backward else 1.0)
		if next >= 1.0 or next < 0.0:
			_cycles += 1 if next >= 1.0 else -1
		_phase = fposmod(next, 1.0)
		if _w_move > 0.5:
			if _phase < before and not _backward:
				anim_event.emit("plant_l")
			elif before < 0.5 and _phase >= 0.5:
				anim_event.emit("plant_r")
	var hips := Vector3.ZERO
	if _w_move < 0.999:
		hips = _sample(idle, _clock * _pace + _seed * 1.37, _sa)
		for i in 17:
			_tgt[i] = _sa[i]
	if _w_move > 0.001:
		var move_hips := Vector3.ZERO
		if _w_run < 0.999:
			move_hips = _sample(walk, _gait_time(walk), _sa)
		if _w_run > 0.001:
			var fast := _sample(run, _gait_time(run), _sb)
			if _w_run < 0.999:
				move_hips = move_hips.lerp(fast, _w_run)
				for i in 17:
					_sa[i] = _sa[i].slerp(_sb[i], _w_run)
			else:
				move_hips = fast
				for i in 17:
					_sa[i] = _sb[i]
		if _w_move < 0.999:
			hips = hips.lerp(move_hips, _w_move)
			for i in 17:
				_tgt[i] = _tgt[i].slerp(_sa[i], _w_move)
		else:
			hips = move_hips
			for i in 17:
				_tgt[i] = _sa[i]
	_hips_tgt = hips * (height / 1.8)
	# lean into turns and into the start and stop of a run, and point the legs where he is going
	var roll := clampf(_turn * _speed_s * 0.02, -0.2, 0.2) * _w_move
	var pitch := clampf(-_accel * 0.018, -0.14, 0.12)
	_tgt[1] = Quaternion.from_euler(Vector3(pitch, 0.0, roll)) * _tgt[1]
	if absf(_heading) > 0.02:
		var turn := Quaternion(Vector3.UP, _heading * _w_move)
		_tgt[0] = turn * _tgt[0]
		_tgt[1] = turn.inverse() * _tgt[1]


## The speed he would walk at, as near to `want` as his take can be played without scurrying or wading.
func own_pace(want: float) -> float:
	if kind == "hero" or manual:
		return want
	if not _base_done:
		_load_base()
	if _base.is_empty():
		return want
	var own := _own_speed() * scale.z * _build_scale.z
	return clampf(want, own * float(CADENCE[0]), own * float(CADENCE[1]))


## How fast the ground goes by under the planted foot of his walk take, on his legs, before his build and size.
func _own_speed() -> float:
	if _own_ms > 0.0:
		return _own_ms
	var walk: Dictionary = _base[1]
	var key := "%s %s" % [model_kind, walk.id]
	if _own_bank.has(key):
		_own_ms = _own_bank[key]
		return _own_ms
	var was := _cur.duplicate()
	var off := _hips_off
	var frames := int(walk.frames)
	var q: Array[Quaternion] = walk.q
	var hips: PackedVector3Array = walk.hips
	var feet: Array = [PackedVector3Array(), PackedVector3Array()]
	for f in frames:
		for i in 17:
			_cur[i] = q[f * 17 + i]
		_hips_off = hips[f] * (height / 1.8)
		_fk()
		feet[0].append(_pos[10] - _pos[0])
		feet[1].append(_pos[16] - _pos[0])
	_cur = was
	_hips_off = off
	var sum := 0.0
	var n := 0
	for at: PackedVector3Array in feet:
		var low := 9.0
		for p in at:
			low = minf(low, p.y)
		for f in frames:
			var next := (f + 1) % frames
			var back := (at[next].z - at[f].z) * float(walk.rate) # -Z is ahead: a planted foot goes back, to +Z
			if at[f].y < low + 0.03 and back > 0.0:
				sum += back
				n += 1
	_own_ms = clampf(sum / maxi(n, 1), 0.6, 1.8)
	_own_bank[key] = _own_ms
	return _own_ms


## Where a foot is `t` of the way through its stride, from the moment its heel lands: [ankle from where it stands, pitch].
## On the ground it goes back exactly as fast as he goes on, heel first, then flat, then up over the toe.
func _foot_path(t: float, stride: float, run: float) -> Array:
	var stance := lerpf(STANCE[0], STANCE[1], run)
	var half := stride * stance * 0.5
	var high := _rest_p[10].y
	if t < stance:
		var k := t / stance
		var pitch := lerpf(0.32, 0.06, run) * (1.0 - smoothstep(0.0, 0.18, k)) - lerpf(0.5, 0.8, run) * smoothstep(0.72, 1.0, k)
		# the point on the ground is what goes back: the heel while the toes are up, the toes once the heel is off
		var on := 0.07 if pitch > 0.0 else -0.13
		var from := Vector3(0, -high, on)
		var turned := from.rotated(Vector3.RIGHT, pitch)
		return [Vector3(0, high + from.y - turned.y, -half + stride * stance * k + from.z - turned.z), pitch]
	var k := (t - stance) / (1.0 - stance)
	var lifted: Array = _foot_path(stance - 0.0001, stride, run)
	var landing: Array = _foot_path(0.0, stride, run)
	var from_: Vector3 = lifted[0]
	var to: Vector3 = landing[0]
	# leaves and meets the ground at its speed, so that nothing drags at either end
	var speed := stride * (1.0 - stance)
	var z := cubic_interpolate(from_.z, to.z, from_.z - speed, to.z + speed, k)
	z = (2.0 * k * k * k - 3.0 * k * k + 1.0) * from_.z + (k * k * k - 2.0 * k * k + k) * speed + (-2.0 * k * k * k + 3.0 * k * k) * to.z + (k * k * k - k * k) * speed
	var y := lerpf(from_.y, to.y, k) + lerpf(0.045, 0.2, run) * pow(maxf(sin(PI * k), 0.0), 0.6)
	return [Vector3(0, y, z), lerpf(float(lifted[1]), float(landing[1]), smoothstep(0.0, 0.8, k))]


## Both feet on their way: the take carries the trunk and the arms, the legs are put where this body's own stride has them.
func _gait_feet(dt: float) -> void:
	var w := smoothstep(0.15, 0.7, _w_move)
	var run := _w_run
	var stride := _stride / maxf(scale.z * _build_scale.z, 0.3) # in model space
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, _heading) # walking backwards the phase runs backwards, and that does the rest
	var turn := Basis(Vector3.UP, _heading)
	var goals: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var pitches: Array[float] = [0.0, 0.0]
	var need := 0.0
	var reach := leg_length() * 0.995
	for i in 2:
		var hip := 8 if i == 0 else 14
		var path := _foot_path(fposmod(_phase + 0.5 * i, 1.0), stride, run)
		var at: Vector3 = path[0]
		var base := Vector3(_rest_p[hip + 2].x * 0.65, 0.0, _rest_p[hip + 2].z)
		var goal := turn * base + ahead * -at.z + Vector3.UP * at.y
		goals[i] = _pos[hip + 2].lerp(goal, w)
		pitches[i] = float(path[1]) * w
		var flat := Vector2(goals[i].x - _pos[hip].x, goals[i].z - _pos[hip].z).length()
		need = maxf(need, _pos[hip].y - (goals[i].y + sqrt(maxf(reach * reach - flat * flat, 0.04))))
	need = clampf(need, 0.0, 0.25 * height / 1.8)
	_gait_drop = maxf(need, move_toward(_gait_drop, need, dt * 0.6))
	for i in 17:
		_pos[i].y -= _gait_drop
	for i in 2:
		var hip := 8 if i == 0 else 14
		var end := _delta[hip + 2]
		_ground_leg(hip, goals[i])
		var flat_foot := Quaternion(Vector3.UP, _heading) * Quaternion(Vector3.RIGHT, pitches[i])
		_delta[hip + 2] = end.slerp(flat_foot, w)
		_locked[i] = false
		_lock_w[i] = 0.0
		_foot_yaw[i] = atan2(_xf.basis.z.x, _xf.basis.z.z)


## The takes hardly move their arms, and each its own way: at a walk each hand goes HAND_SWING metres, against the leg on
## its side, whatever the body. Only a free arm: one that carries, holds up or does something is left to it.
func _swing_arms() -> void:
	var w := smoothstep(0.15, 0.7, _w_move) * (1.0 - _w_run)
	if w <= 0.001 or _action != "" or not sits.is_empty() or downed or ragdolling:
		return
	var drive := cos(TAU * _phase) # 1 as the left heel lands: the right hand is ahead
	var size := maxf(scale.z * _build_scale.z, 0.3)
	for n in 2:
		if _holds[n] or (n == 1 and (_shown > 0.0 or not _strands.is_empty() and shows)):
			continue
		var s := -1.0 if n == 0 else 1.0
		var arm := 5 if n == 0 else 11
		var reach := (_rest_p[arm].distance_to(_rest_p[arm + 1]) + _rest_p[arm + 1].distance_to(_rest_p[arm + 2])) * 0.95
		var ahead := 0.02 + HAND_SWING * 0.5 * drive * s / size
		var at := Vector3(_pos[arm].x + s * 0.06, 0.0, _pos[2].z - ahead)
		var off := Vector2(at.x - _pos[arm].x, at.z - _pos[arm].z).length()
		at.y = _pos[arm].y - sqrt(maxf(reach * reach - off * off, 0.05))
		set_ik(ARM_L + n, at, Vector3(s * 0.3, 0.0, 1.0), w)


func _gait_time(baked: Dictionary) -> float:
	return float(baked.zero) + (_phase + posmod(_cycles, int(baked.cycles))) * float(baked.period)


## The action clip over whatever is underneath. Overlays own the upper body only; "upper" clips
## give the legs back to locomotion as soon as he moves.
func _apply_clip() -> void:
	var hips := _sample(_clip, _clip_t, _sa) * (height / 1.8)
	if _spec.get("rests", false): # the clip is made for hips 0.866 m up: longer legs, and he would lie above the floor
		hips.y *= _rest_p[0].y / (0.866 * height / 1.8)
	if _spec.get("fist", false):
		# a closed, straight wrist: captured hands flop
		_sa[7] = Quaternion.IDENTITY.slerp(_sa[7], 0.25)
		_sa[13] = Quaternion.IDENTITY.slerp(_sa[13], 0.25)
	var legs := 1.0
	if _spec.get("overlay", false) or not sits.is_empty() and not _spec.has("move"): # whoever sits does it with his arms only
		legs = 0.0
	elif _spec.get("upper", false):
		legs = 1.0 - smoothstep(0.1, 0.8, _speed_s)
	if _action == "fall" or _action == "tumble":
		_crumple()
	if _spec.get("drive", 0.0) > 0.0:
		hips += _lunge(legs * float(_spec.drive))
	if legs >= 0.999:
		for i in 17:
			_tgt[i] = _sa[i]
		_hips_tgt = hips
		for i in 4:
			_ik_weight[i] = 0.0
		return
	_tgt[0] = _tgt[0].slerp(_sa[0], legs)
	_hips_tgt = _hips_tgt.lerp(hips, legs)
	if sits.is_empty() and not _spec.get("turns", false):
		_tgt[1] = _tgt[1].slerp(_sa[1], lerpf(0.6, 1.0, legs))
	else: # his hips are tipped back or turned: his back makes up for it, or his arms go where his seat points
		_tgt[1] = _tgt[1].slerp(_tgt[0].inverse() * _sa[0] * _sa[1], 0.8)
	for i: int in [2, 3, 4, 5, 6, 7, 11, 12, 13]:
		_tgt[i] = _sa[i]
	if legs > 0.001:
		for i: int in [8, 9, 10, 14, 15, 16]:
			_tgt[i] = _tgt[i].slerp(_sa[i], legs)


## Between the blow and the floor nobody is a plank: the joints let go, the body folds round the
## blow, knees and arms trail and flail, and it all runs out as he lands.
func _crumple() -> void:
	var ground: float = _clip.ground
	var onset: float = _clip.onset
	_limp = smoothstep(onset, onset + 0.16, _clip_t) * (1.0 - smoothstep(ground - 0.04, ground + 0.22, _clip_t))
	if _limp <= 0.01:
		return
	var side := -1.0 if _seed % 2 == 0 else 1.0
	var t := _clock * (7.0 + _seed % 3) + _seed
	var back := -1.0 if _fell == "front" else 1.0
	var bend := func(i: int, x: float, y: float = 0.0, z: float = 0.0) -> void:
		_sa[i] = _sa[i] * Quaternion.IDENTITY.slerp(Quaternion.from_euler(Vector3(x, y, z)), _limp)
	# folded at the waist, twisted to one side, head whipping after
	bend.call(1, -0.42 * back, 0.3 * side, 0.22 * side)
	bend.call(2, -0.34 * back, 0.26 * side, 0.12 * side)
	bend.call(3, -0.3 * back, 0.0, -0.2 * side)
	bend.call(4, -0.22 * back + sin(t) * 0.18, 0.0, 0.0)
	# one knee drawn up, the other trailing; never the same two legs twice
	var high := 8 if side < 0.0 else 14
	var trail := 14 if side < 0.0 else 8
	bend.call(high, 1.05 + sin(t * 0.9) * 0.2, 0.0, 0.16 * side)
	bend.call(high + 1, -1.35 + sin(t * 1.1) * 0.25)
	bend.call(trail, 0.28 + cos(t * 0.8) * 0.25, 0.0, -0.22 * side)
	bend.call(trail + 1, -0.75 + cos(t) * 0.3)
	for n in 2:
		var a := 5 if n == 0 else 11
		var out := -1.0 if n == 0 else 1.0
		var loose := Quaternion.from_euler(Vector3(0.7 * back + sin(t * 1.2 + n * 2.1) * 0.7, 0.0, out * (0.75 + 0.3 * cos(t + n))))
		_sa[a] = _sa[a].slerp(loose, _limp * 0.85)
		_sa[a + 1] = _sa[a + 1].slerp(Quaternion(Vector3.RIGHT, 0.7 + 0.4 * sin(t * 1.4 + n)), _limp * 0.8)
		_sa[a + 2] = _sa[a + 2].slerp(Quaternion(Vector3.RIGHT, sin(t * 1.7 + n) * 0.5), _limp)


## A punch comes from the floor: weight back, then a step in with the lead foot, hips turning
## through, the rear heel coming up. Returns the travel of the hips.
func _lunge(weight: float) -> Vector3:
	var hit: float = (_clip.events as Dictionary).get("hit", 0.3)
	var t := (_clip_t - hit) / _rate
	var strike: float = _clip.get("strike", 1.0)
	var stance := smoothstep(-0.24, -0.04, t) * (1.0 - smoothstep(0.22, 0.46, t)) * weight
	var load := smoothstep(-0.24, -0.13, t) * (1.0 - smoothstep(-0.12, -0.02, t)) * weight
	var blow := smoothstep(-0.12, 0.0, t) * (1.0 - smoothstep(0.1, 0.4, t)) * weight
	var lead := 0 if strike > 0.0 else 1
	# the step itself leaves the floor
	var lift := sin(PI * clampf((t + 0.22) / 0.2, 0.0, 1.0)) * 0.07 + sin(PI * clampf((t - 0.22) / 0.24, 0.0, 1.0)) * 0.05
	_stagger[lead] = Vector3(0.0, lift * weight, -0.27 * stance)
	_stagger[1 - lead] = Vector3(0.04 * strike * stance, 0.0, 0.13 * stance)
	_heel[1 - lead] = blow
	_heel[lead] = 0.0
	# positive yaw turns left: a right hand drives the right hip forward
	var turn := Quaternion(Vector3.UP, (blow * 0.42 - load * 0.3) * strike)
	_sa[0] = turn * _sa[0]
	_sa[1] = Quaternion.IDENTITY.slerp(turn.inverse(), 0.35) * _sa[1] * Quaternion(Vector3.RIGHT, -0.12 * blow + 0.06 * load)
	var travel := Vector3(0.0, -0.04 * stance - 0.02 * load - 0.04 * blow, 0.07 * load - 0.15 * blow) * (height / 1.8)
	_dip = travel.y
	return travel


## Soles on the floor, and a foot that is down stays where it landed until it lifts.
func _plant_feet(dt: float) -> void:
	var floor_y := _rest_p[10].y
	if _pose_blend > 0.01 and _pose_name == "ride":
		for i in 2:
			var ankle := 10 if i == 0 else 16
			_ground_leg(8 if i == 0 else 14, _pos[ankle].lerp(_rest_p[ankle], _pose_blend))
		return
	var low := minf(_pos[10].y, _pos[16].y) - _dip
	var want := floor_y - low
	# never sink; only pull a floating body down when it has no flight phase
	want = want if want > 0.0 else want * (1.0 - _w_run)
	_ground = want if want > _ground else move_toward(_ground, want, dt * 1.2)
	if absf(_ground) > 0.001:
		for i in 17:
			_pos[i].y += _ground
	if _w_move > 0.15 and _stagger[0] == Vector3.ZERO and _stagger[1] == Vector3.ZERO and _heel[0] <= 0.0 and _heel[1] <= 0.0:
		_gait_feet(dt)
		return
	_gait_drop = 0.0
	var inv := _xf.affine_inverse()
	var facing := atan2(_xf.basis.z.x, _xf.basis.z.z)
	var standing := _w_move < 0.3 and _speed_s < 0.4 and detail < 2
	if standing:
		_pivot_feet(dt, facing)
	for i in 2:
		var hip := 8 if i == 0 else 14
		var ankle := hip + 2
		var at := _pos[ankle]
		var shift := _stagger[i]
		var twist := 0.0
		if shift != Vector3.ZERO or _heel[i] > 0.0:
			# the blow decides where this foot goes
			_ground_leg(hip, Vector3(at.x + shift.x, maxf(at.y, floor_y) + shift.y + 0.055 * _heel[i], at.z + shift.z))
			_delta[ankle] = Quaternion(Vector3.RIGHT, -0.6 * _heel[i]) * _delta[ankle]
			_locked[i] = false
			_lock_w[i] = 0.0
			_foot_yaw[i] = facing
			continue
		var goal := at
		if standing and _pivot[i] >= 0.0:
			# lift, swing round, put down
			var k := smoothstep(0.0, 1.0, _pivot[i])
			var from := inv * _pivot_from[i]
			goal = Vector3(lerpf(from.x, at.x, k), at.y + sin(PI * _pivot[i]) * 0.075, lerpf(from.z, at.z, k))
			twist = lerp_angle(angle_difference(facing, _pivot_yaw[i]), 0.0, k)
			_locked[i] = false
			_lock_w[i] = 0.0
		else:
			var down := at.y < floor_y + 0.045
			if _locked[i]:
				var held := inv * _lock_at[i]
				if not down or Vector2(held.x - at.x, held.z - at.z).length() > 0.32:
					_locked[i] = false
			elif down and _lock_w[i] <= 0.0:
				_locked[i] = true
				_lock_at[i] = _xf * at
				_foot_yaw[i] = facing
			_lock_w[i] = move_toward(_lock_w[i], 1.0 if _locked[i] else 0.0, dt * 10.0)
			if _lock_w[i] > 0.0:
				var held := inv * _lock_at[i]
				held.y = at.y
				goal = at.lerp(held, _lock_w[i])
				if standing:
					twist = clampf(angle_difference(facing, _foot_yaw[i]), -1.0, 1.0) * _lock_w[i]
		goal.y = maxf(goal.y, floor_y)
		if goal.distance_squared_to(at) > 0.00001:
			_ground_leg(hip, goal)
		if absf(twist) > 0.01:
			# the sole keeps its heading; hip, shin and ankle share the twist
			_delta[hip] = Quaternion((_pos[hip] - _pos[hip + 1]).normalized(), twist * 0.4) * _delta[hip]
			_delta[hip + 1] = Quaternion((_pos[hip + 1] - _pos[ankle]).normalized(), twist * 0.75) * _delta[hip + 1]
			_delta[ankle] = Quaternion(Vector3.UP, twist) * _delta[ankle]


## Turning on the spot: feet hold until the body has turned past them, then step round one by one,
## the foot on the side of the turn first.
func _pivot_feet(dt: float, facing: float) -> void:
	for i in 2:
		if _pivot[i] >= 0.0:
			_pivot[i] += dt / 0.24
			if _pivot[i] >= 1.0:
				_pivot[i] = -1.0
	if _pivot[0] >= 0.0 or _pivot[1] >= 0.0:
		return
	var first := 0 if _turn > 0.0 else 1
	for n in 2:
		var i := first if n == 0 else 1 - first
		if _lock_w[i] <= 0.5:
			continue
		var off := absf(angle_difference(facing, _foot_yaw[i]))
		var ankle := 10 if i == 0 else 16
		var held := _xf.affine_inverse() * _lock_at[i]
		var gone := Vector2(held.x - _pos[ankle].x, held.z - _pos[ankle].z).length()
		# once the first is round the second follows sooner, so he ends up square
		var led := n == 1 and absf(angle_difference(facing, _foot_yaw[first])) < 0.25
		if off > (0.3 if led else 0.5) or gone > 0.2:
			_pivot[i] = 0.0
			_pivot_from[i] = _lock_at[i]
			_pivot_yaw[i] = _foot_yaw[i]
			anim_event.emit("pivot_l" if i == 0 else "pivot_r")
			return


## Rolls, kneels and get-ups must not pass through the ground, and a body that is down rests on it.
func _above_floor(settle: bool) -> void:
	var low := 9.0
	if settle and _clip_t > float(_clip.get("ground", 0.0)):
		# the trunk lies on the floor; the limbs find it by themselves (see _go_limp)
		for i: int in [0, 1, 2, 4, 9, 15]:
			low = minf(low, _pos[i].y - (0.0 if i == 4 or i >= 9 else 0.035))
	else:
		for i in 17:
			low = minf(low, _pos[i].y)
	# knees, hips and skull have flesh around the joint
	var lift := 0.09 - low
	if lift > 0.0 or settle:
		for i in 17:
			_pos[i].y += lift


## A body that is down has no strength in it: arms and legs sink to the floor where they lie.
func _go_limp(dt: float) -> void:
	var landed := downed and not _clip.is_empty() and _clip_t > float(_clip.ground)
	_drape = move_toward(_drape, 1.0 if landed else 0.0, dt * (2.4 if landed else 5.0))
	if _drape <= 0.0:
		return
	var k := smoothstep(0.0, 1.0, _drape)
	# lay the trunk flat: tip the whole body until pelvis and chest rest at the same height
	var spine := _pos[0] - _pos[2]
	var level := Vector3(spine.x, 0.0, spine.z)
	if level.length_squared() > 0.01:
		level = level.normalized() * spine.length()
		var tip := Quaternion.IDENTITY.slerp(Quaternion(spine.normalized(), level.normalized()), k)
		var pivot := _pos[2]
		var low := 9.0
		for i in 17:
			_pos[i] = pivot + tip * (_pos[i] - pivot)
			_delta[i] = tip * _delta[i]
			if i < 5 and i != 3:
				low = minf(low, _pos[i].y - (0.0 if i == 4 else 0.03))
		var settle := (0.09 - low) * k
		for i in 17:
			_pos[i].y += settle
	for n in 2:
		var out := _delta[2] * Vector3(-1.0 if n == 0 else 1.0, 0.0, 0.0)
		out.y = 0.0
		out = out.normalized() if out.length_squared() > 0.04 else Vector3(-1.0 if n == 0 else 1.0, 0.0, 0.0)
		var a := 5 if n == 0 else 11
		_sink(a, a + 1, 0.055, out, 0.45, k)
		_sink(a + 1, a + 2, 0.045, out, 0.1, k)
		_delta[a + 2] = _delta[a + 1]
		a = 8 if n == 0 else 14
		_sink(a, a + 1, 0.075, out, 0.0, k)
		_sink(a + 1, a + 2, 0.075, out, 0.0, k)


## Swing bone a until the joint at its end, b, lies `rest` above the floor; everything below follows.
func _sink(a: int, b: int, rest: float, out: Vector3, least: float, k: float) -> void:
	var dir := _pos[b] - _pos[a]
	var length := dir.length()
	var drop := clampf(rest - _pos[a].y, -length * 0.97, length * 0.97)
	if length < 0.01:
		return
	if dir.y < drop:
		k = 1.0 # never through the floor, limp or not
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length() < length * 0.15:
		flat += out * length * 0.3
	flat = flat.normalized()
	# arms come down beside the body, never through it
	if flat.dot(out) < least:
		flat = (flat + out * (least - flat.dot(out))).normalized()
	var to := flat * sqrt(length * length - drop * drop) + Vector3.UP * drop
	var turn := Quaternion.IDENTITY.slerp(Quaternion(dir / length, to / length), k)
	_delta[a] = turn * _delta[a]
	var was := _pos[b]
	_pos[b] = _pos[a] + turn * dir
	# the rest of the limb moves along before its own turn
	var c := b + 1
	if c < 17 and PARENTS[c] == b:
		_delta[b] = turn * _delta[b]
		_pos[c] = _pos[b] + turn * (_pos[c] - was)


## Small two-bone correction that bends the leg the clip already has, so twist never flips.
func _ground_leg(a: int, target: Vector3) -> void:
	var b := a + 1
	var c := a + 2
	var root := _pos[a]
	var upper := _pos[b] - root
	var lower := _pos[c] - _pos[b]
	var l1 := upper.length()
	var l2 := lower.length()
	var to := target - root
	var dist := clampf(to.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.999)
	var n := to.normalized()
	# keep the knee on the side it is already bent to, or ahead when straight
	var pole := upper - n * upper.dot(n) + _delta[a] * Vector3(0.0, 0.0, -0.02)
	var side := pole - n * pole.dot(n)
	side = side.normalized() if side.length_squared() > 0.0000001 else Vector3.FORWARD
	var cos_a := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var new_upper := (n * cos_a + side * sqrt(1.0 - cos_a * cos_a)) * l1
	var new_lower := n * dist - new_upper
	_delta[a] = Quaternion(upper / l1, new_upper / l1) * _delta[a]
	_delta[b] = Quaternion(lower / l2, new_lower.normalized()) * _delta[b]
	_pos[b] = root + new_upper
	_pos[c] = root + n * dist


# ---------------------------------------------------------------- hands

func _find_curls() -> void:
	_curl_rest.clear()
	for n in 4:
		_curls[n] = skeleton.find_bone(CURLS[n])
		_curl_rest.append(skeleton.get_bone_rest(_curls[n]).basis.get_rotation_quaternion() if _curls[n] >= 0 else Quaternion())
	# whatever is put in a hand is held, not balanced on the palm
	skeleton.child_entered_tree.connect(func(child: Node) -> void: _note_hold(child, true))
	skeleton.child_exiting_tree.connect(func(child: Node) -> void: _note_hold(child, false))


func _note_hold(child: Node, held: bool) -> void:
	if child is BoneAttachment3D:
		var bone := (child as BoneAttachment3D).bone_name
		if bone == "hand.L" or bone == "hand.R":
			var side := 0 if bone == "hand.L" else 1
			_holds[side] = held
			if held and child is Phone: # in his pocket half the time
				(child as Phone).visibility_changed.connect(func() -> void: _holds[side] = (child as Phone).visible)


## Fists to hit with, a grip on what is held, half-open fingers otherwise.
func _close_hands(dt: float) -> void:
	for n in 2:
		var want := 0.34 + 0.05 * sin(_clock * 0.6 + n + _seed)
		if _holds[n]:
			want = 0.86
		elif downed or ragdolling:
			want = 0.26
		elif _action != "" and (_spec.get("fist", false) or _spec.get("drive", 0.0) > 0.0):
			want = 1.0
		elif _w_run > 0.3:
			want = 0.62
		elif _action in ["wave", "voss_beckon", "cower", "dive"]:
			want = 0.08
		var now := want if _grip[n] < 0.0 else lerpf(_grip[n], want, 1.0 - exp(-18.0 * dt))
		if absf(now - _grip[n]) < 0.004:
			continue
		_grip[n] = now
		for b in 2:
			skeleton.set_bone_pose_rotation(_curls[n * 2 + b], _curl_rest[n * 2 + b] * Quaternion(Vector3.RIGHT, now * (1.4 if b == 0 else 1.65)))


# ---------------------------------------------------------------- loose bones

## Skeleton bones called swing_* (hair, chains, coat tails) trail on damped springs.
func _find_swings() -> void:
	_swings.clear()
	for b in skeleton.get_bone_count():
		if not skeleton.get_bone_name(b).begins_with("swing_") or skeleton.get_bone_parent(b) < 0:
			continue
		var length := 0.14
		var axis := Vector3.UP
		var kids := skeleton.get_bone_children(b)
		if not kids.is_empty():
			var at := skeleton.get_bone_rest(kids[0]).origin
			if at.length() > 0.02:
				length = at.length()
				axis = at / length
		var braid := skeleton.get_bone_name(b).begins_with("swing_braid")
		_swings.append({"bone": b, "parent": skeleton.get_bone_parent(b), "axis": axis, "length": length,
			"tip": Vector3.INF, "vel": Vector3.ZERO, "hangs": skeleton.find_bone("chest") if braid else -1,
			"limit": deg_to_rad(9.0 if braid else 40.0)})


func _swing_bones(dt: float) -> void:
	if not is_inside_tree() or not skeleton.is_inside_tree():
		return
	var world := skeleton.global_transform
	var step := clampf(dt, 0.001, 0.033)
	for swing in _swings:
		var rest := skeleton.get_bone_rest(swing.bone)
		var base := world * skeleton.get_bone_global_pose(swing.parent) * rest
		var axis: Vector3 = swing.axis
		var length: float = swing.length * base.basis.get_scale().y
		var toward := (base.basis * axis).normalized()
		if swing.hangs >= 0:
			# hair that lies down the back stays there when the head nods or turns
			var chest: int = swing.hangs
			var carried := skeleton.get_bone_global_pose(chest) * skeleton.get_bone_global_rest(chest).affine_inverse()
			toward = (world.basis * carried.basis * skeleton.get_bone_global_rest(swing.bone).basis * axis).normalized()
		var home := base.origin + toward * length
		var tip: Vector3 = swing.tip
		if not tip.is_finite() or tip.distance_squared_to(home) > 1.0:
			tip = home
			swing.vel = Vector3.ZERO
		var vel: Vector3 = swing.vel
		vel += ((home - tip) * 140.0 + Vector3.DOWN * 4.0) * step
		vel *= exp(-9.0 * step)
		var way := (tip + vel * step - base.origin).normalized()
		var stray := toward.angle_to(way)
		if stray > float(swing.limit):
			way = toward.slerp(way, float(swing.limit) / stray)
		var next := base.origin + way * length
		swing.vel = (next - tip) / step
		swing.tip = next
		var local := (base.basis.inverse() * (next - base.origin)).normalized()
		skeleton.set_bone_pose_rotation(swing.bone, rest.basis.get_rotation_quaternion() * Quaternion(axis, local))
