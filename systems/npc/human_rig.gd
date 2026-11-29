class_name HumanRig
extends Node3D
## Procedural low-poly person: jointed legs/arms/head on pivots with a walk
## cycle and a few poses, dressed from an outfit table. Feet at y = 0,
## facing -Z. Meshes are cached per outfit + colour so crowds stay cheap.
##
## Outfits (see OUTFITS): traditional (dishdasha + red shmagh + agal),
## elder (suit jacket over the dishdasha), thobe (embroidered, older women),
## hijab, abaya, casual_m, casual_f, suit, officer, staff, porter, kid, vendor.

const OUTFITS := {
	"traditional": {"robe": "f2f0ea", "head": "shmagh", "agal": true, "shoes": "6b4a2f", "beard": "short"},
	"elder": {"robe": "cfc7b8", "jacket": "3a3633", "head": "shmagh", "agal": true, "shoes": "3a2a1f", "beard": "moustache", "hair": "d8d8d8"},
	"thobe": {"robe_mat": "embroidery", "head": "shasheh", "shoes": "2a2220"},
	"hijab": {"coat": ["5a4a5c", "3f4f5f", "6b5a48", "2f3a33", "7a6a7a"], "head": "hijab", "hijab": ["c9b8a8", "2e2e3a", "8a5a6a", "d8c8b0", "4a5a7a"], "pants": "2a2a30", "shoes": "2a2a2a"},
	"abaya": {"robe": "151518", "head": "hijab", "hijab": ["151518"], "shoes": "151518"},
	"casual_m": {"shirt": ["e8e6e0", "2f4f6f", "7a2a2a", "3a5a3a", "d9c9a0", "1c1c1c", "5a6a7a"], "pants": "denim", "shoes": "e8e8e8", "hair_style": "short"},
	"casual_f": {"shirt": ["d98a7a", "e8d8c0", "6a7a9a", "2a2a2a", "b04a5a"], "pants": "denim", "shoes": "2a2a2a", "hair_style": "long"},
	"suit": {"jacket": "24262c", "pants": "24262c", "shirt": ["f2f2f2"], "tie": "7a1f24", "shoes": "1a1a1a", "hair_style": "short"},
	"officer": {"shirt": ["4b5a3a"], "pants": "3d4a30", "shoes": "1a1a1a", "cap": "3d4a30"},
	"staff": {"shirt": ["1f3a6a"], "pants": "1f2a40", "vest": "e6c21a", "shoes": "1a1a1a", "hair_style": "short"},
	"porter": {"shirt": ["2a5a9a"], "pants": "2a5a9a", "shoes": "1a1a1a", "cap": "2a5a9a"},
	"kid": {"shirt": ["d14a3a", "3a8ad1", "e6c21a", "4aa04a"], "pants": "2a3a6a", "shoes": "e8e8e8", "scale": 0.62, "hair_style": "short"},
	"vendor": {"shirt": ["8a8070", "6a7060", "7a6a5a"], "pants": "4a4540", "shoes": "3a3a3a", "cap": "5a5248", "beard": "stubble"},
	"mohammed": {"shirt": ["ece8de"], "pants": "3a3f4a", "shoes": "2a2420", "beard": "short", "hair_style": "short"},
	"tout": {"shirt": ["7a6a55", "5a5a62"], "pants": "2f2f2f", "shoes": "2a2a2a", "beard": "moustache", "hair_style": "short"},
	"travel": {"shirt": ["3b5a7a"], "pants": "denim", "shoes": "6b4a2f", "beard": "short", "hair_style": "short"},
}

## Old "look" names and the wardrobe ids mapped to outfits.
const LOOK_TO_OUTFIT := {
	"player": "traditional", "woman": "hijab", "woman2": "casual_f", "traveler": "",
	"casual": "casual_m", "smart": "suit", "friday": "traditional",
}
const TRAVELER_OUTFITS := ["casual_m", "casual_m", "casual_f", "hijab", "suit", "traditional", "elder", "abaya", "casual_m", "thobe"]


static func outfit_for(look: String, seed_val: int) -> String:
	if OUTFITS.has(look):
		return look
	var o: String = LOOK_TO_OUTFIT.get(look, "")
	if o == "":
		return TRAVELER_OUTFITS[absi(seed_val) % TRAVELER_OUTFITS.size()]
	return o
const SKIN := ["c89670", "b98660", "a87450", "d4a582", "9c6a48", "c08a64"]
const HAIR := ["15110e", "1f1712", "2a1d15", "3a2a20"]

var outfit := "casual_m"
var seed_value := 0
var speed := 0.0
var pose := "stand"

var _hips: Node3D
var _torso: Node3D
var _head: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _knee_l: Node3D
var _knee_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _elbow_l: Node3D
var _elbow_r: Node3D
var _skirt: Node3D
var _phase := 0.0
var _t := 0.0
var _scale := 1.0
var _robe := false
var _held: Node3D

static var _cache: Dictionary = {}


static func make(outfit_name: String, seed_val := 0) -> HumanRig:
	var r := HumanRig.new()
	r.outfit = outfit_name
	r.seed_value = seed_val
	return r


func _ready() -> void:
	_build()


func set_speed(v: float) -> void:
	speed = v


func set_pose(p: String) -> void:
	pose = p


## Attach something to the right hand (water bottle, phone, tea glass...).
func hold(node: Node3D) -> void:
	if is_instance_valid(_held):
		_held.queue_free()
	_held = node
	if _elbow_r:
		_elbow_r.add_child(node)
		node.position = Vector3(0, -0.3, -0.04)


# --- build ---------------------------------------------------------------------------

func _pick(v: Variant, rng: RandomNumberGenerator) -> String:
	if v is Array:
		return v[rng.randi() % v.size()]
	return str(v)


func _build() -> void:
	var o: Dictionary = OUTFITS.get(outfit, OUTFITS.casual_m)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(outfit) + seed_value * 7919
	var skin := Color(_pick(SKIN, rng))
	var hair := Color(o.get("hair", _pick(HAIR, rng)))
	_scale = float(o.get("scale", 1.0)) * rng.randf_range(0.95, 1.05)
	scale = Vector3.ONE * _scale
	_robe = o.has("robe") or o.has("robe_mat") or outfit == "hijab"
	var shirt := Color(_pick(o.get("shirt", ["e8e6e0"]), rng))
	var torso_col := Color(o.get("jacket", o.get("robe", shirt.to_html()))) if not o.has("robe_mat") else Color.WHITE
	if outfit == "hijab":
		torso_col = Color(_pick(o.coat, rng))
	var pants_mat := "denim" if o.get("pants", "") == "denim" else "cloth"
	var pants_col := Color("33496b").lerp(Color("4a6184"), rng.randf()) if pants_mat == "denim" else Color(o.get("pants", "2a2a30"))
	var shoes := Color(o.get("shoes", "2a2a2a"))
	var robe_mat: String = o.get("robe_mat", "cloth")
	var robe_col := torso_col if outfit == "hijab" else (Color(o.get("robe", "ffffff")) if o.has("robe") else Color.WHITE)
	var key := "%s|%d" % [outfit, seed_value % 6]

	_hips = _pivot(self, Vector3(0, 0.95, 0))
	_leg_l = _pivot(_hips, Vector3(-0.1, -0.02, 0))
	_leg_r = _pivot(_hips, Vector3(0.1, -0.02, 0))
	for side in [_leg_l, _leg_r]:
		var thigh := MeshBuilder.new()
		thigh.color = pants_col if not _robe else robe_col
		thigh.cylinder(pants_mat if not _robe else robe_mat, Vector3(0, -0.46, 0), 0.065, 0.46, 8, Vector3.UP, false, 0.085)
		_mesh(side, "thigh|" + key + str(pants_col), thigh)
		var knee := _pivot(side, Vector3(0, -0.46, 0))
		var shin := MeshBuilder.new()
		shin.color = pants_col if not _robe else robe_col
		shin.cylinder(pants_mat if not _robe else robe_mat, Vector3(0, -0.42, 0), 0.045, 0.42, 8, Vector3.UP, false, 0.058)
		shin.color = shoes
		shin.box("leather", Vector3(0, -0.45, -0.04), Vector3(0.1, 0.07, 0.24))
		_mesh(knee, "shin|" + key + str(pants_col) + str(shoes), shin)
		if side == _leg_l:
			_knee_l = knee
		else:
			_knee_r = knee

	_torso = _pivot(_hips, Vector3.ZERO)
	var torso := MeshBuilder.new()
	torso.color = torso_col
	var torso_mat := robe_mat if o.has("robe_mat") else "cloth"
	torso.cylinder(torso_mat, Vector3(0, 0.0, 0), 0.18, 0.3, 10, Vector3.UP, false, 0.215)
	torso.cylinder(torso_mat, Vector3(0, 0.3, 0), 0.215, 0.2, 10, Vector3.UP, false, 0.17)
	torso.sphere(torso_mat, Vector3(0, 0.47, 0), Vector3(0.19, 0.06, 0.13), 3, 10)
	if o.has("jacket") and outfit == "suit":
		torso.color = Color("f2f2f2")
		torso.box("cloth", Vector3(0, 0.42, -0.135), Vector3(0.09, 0.18, 0.02))
		torso.color = Color(o.tie)
		torso.box("cloth", Vector3(0, 0.36, -0.15), Vector3(0.04, 0.24, 0.015))
	if o.has("vest"):
		torso.color = Color(o.vest)
		torso.cylinder("cloth", Vector3(0, 0.12, 0), 0.185, 0.36, 10, Vector3.UP, false, 0.205)
	if o.has("jacket") and o.has("robe"):
		# Elder: suit jacket worn over the dishdasha, robe visible below.
		torso.color = Color(o.jacket)
		torso.cylinder("cloth", Vector3(0, -0.12, 0), 0.215, 0.5, 10, Vector3.UP, false, 0.205)
	torso.color = skin
	torso.cylinder("skin", Vector3(0, 0.5, 0), 0.05, 0.1, 8)
	_mesh(_torso, "torso|" + key + str(torso_col), torso)

	if _robe:
		_skirt = _pivot(_hips, Vector3(0, 0.02, 0))
		var skirt := MeshBuilder.new()
		skirt.color = robe_col
		skirt.cylinder(robe_mat, Vector3(0, -0.86, 0), 0.27, 0.88, 14, Vector3.UP, false, 0.19)
		_mesh(_skirt, "skirt|" + key + str(robe_col), skirt)

	# Arms.
	_arm_l = _pivot(_torso, Vector3(-0.25, 0.45, 0))
	_arm_r = _pivot(_torso, Vector3(0.25, 0.45, 0))
	var sleeve := torso_col if not o.has("vest") else shirt
	if o.has("jacket"):
		sleeve = Color(o.jacket)
	for side in [_arm_l, _arm_r]:
		var up := MeshBuilder.new()
		up.color = sleeve
		up.cylinder(torso_mat, Vector3(0, -0.3, 0), 0.055, 0.3, 8, Vector3.UP, false, 0.068)
		_mesh(side, "upper|" + key + str(sleeve), up)
		var elbow := _pivot(side, Vector3(0, -0.3, 0))
		var low := MeshBuilder.new()
		low.color = sleeve if (_robe or o.has("jacket") or outfit == "officer") else skin
		low.cylinder(torso_mat if (_robe or o.has("jacket")) else "skin", Vector3(0, -0.26, 0), 0.042, 0.26, 8, Vector3.UP, false, 0.054)
		low.color = skin
		low.box("skin", Vector3(0, -0.3, -0.01), Vector3(0.06, 0.09, 0.04))
		_mesh(elbow, "lower|" + key + str(sleeve) + str(skin), low)
		if side == _arm_l:
			_elbow_l = elbow
		else:
			_elbow_r = elbow

	# Head.
	_head = _pivot(_torso, Vector3(0, 0.62, 0))
	var head := MeshBuilder.new()
	head.color = skin
	head.sphere("skin", Vector3(0, 0.08, 0), Vector3(0.1, 0.125, 0.115), 6, 10)
	head.box("skin", Vector3(0, 0.07, -0.115), Vector3(0.03, 0.05, 0.04))
	head.sphere("skin", Vector3(-0.1, 0.08, 0.0), Vector3(0.018, 0.03, 0.02), 3, 6)
	head.sphere("skin", Vector3(0.1, 0.08, 0.0), Vector3(0.018, 0.03, 0.02), 3, 6)
	head.color = Color("1a1410")
	head.box("hair", Vector3(-0.04, 0.1, -0.105), Vector3(0.025, 0.012, 0.01))
	head.box("hair", Vector3(0.04, 0.1, -0.105), Vector3(0.025, 0.012, 0.01))
	head.color = hair
	head.box("hair", Vector3(-0.042, 0.125, -0.108), Vector3(0.04, 0.01, 0.01))
	head.box("hair", Vector3(0.042, 0.125, -0.108), Vector3(0.04, 0.01, 0.01))
	match str(o.get("beard", "")):
		"short":
			head.sphere("hair", Vector3(0, 0.0, -0.05), Vector3(0.085, 0.07, 0.075), 4, 8)
		"moustache":
			head.box("hair", Vector3(0, 0.035, -0.112), Vector3(0.06, 0.014, 0.014))
		"stubble":
			head.color = skin.darkened(0.25)
			head.sphere("skin", Vector3(0, 0.01, -0.04), Vector3(0.08, 0.06, 0.07), 4, 8)
	head.color = hair
	match str(o.get("head", "")):
		"shmagh":
			_shmagh(head)
		"hijab":
			head.color = Color(_pick(o.get("hijab", ["2e2e3a"]), rng))
			head.sphere("cloth", Vector3(0, 0.09, 0.035), Vector3(0.132, 0.15, 0.14), 6, 10)
			head.cylinder("cloth", Vector3(0, -0.12, 0.02), 0.2, 0.16, 12, Vector3.UP, false, 0.1)
		"shasheh":
			head.color = Color("f2efe8")
			head.sphere("cloth", Vector3(0, 0.1, 0.035), Vector3(0.13, 0.145, 0.138), 6, 10)
			head.box("cloth", Vector3(0, -0.05, 0.1), Vector3(0.24, 0.28, 0.04))
		_:
			if o.has("cap"):
				head.color = Color(o.cap)
				head.cylinder("cloth", Vector3(0, 0.15, 0.0), 0.115, 0.07, 10)
				head.box("cloth", Vector3(0, 0.16, -0.12), Vector3(0.16, 0.015, 0.09))
			elif o.get("hair_style", "") == "long":
				head.sphere("hair", Vector3(0, 0.12, 0.015), Vector3(0.11, 0.1, 0.12), 5, 9)
				head.box("hair", Vector3(0, -0.02, 0.07), Vector3(0.2, 0.26, 0.05))
			else:
				head.sphere("hair", Vector3(0, 0.13, 0.01), Vector3(0.105, 0.07, 0.115), 5, 9)
	_mesh(_head, "head|" + key + str(skin) + str(hair), head)


func _shmagh(head: MeshBuilder) -> void:
	# Red-and-white shmagh over the head, draped behind and over the shoulders,
	# held by the black double-ring agal.
	head.color = Color.WHITE
	head.sphere("shmagh", Vector3(0, 0.12, 0.01), Vector3(0.122, 0.11, 0.13), 6, 10)
	head.quad("shmagh", Vector3(-0.13, 0.1, -0.02), Vector3(-0.13, 0.1, 0.1), Vector3(-0.17, -0.2, 0.14), Vector3(-0.2, -0.2, -0.02), Vector3.LEFT)
	head.quad("shmagh", Vector3(0.13, 0.1, 0.1), Vector3(0.13, 0.1, -0.02), Vector3(0.2, -0.2, -0.02), Vector3(0.17, -0.2, 0.14), Vector3.RIGHT)
	head.quad("shmagh", Vector3(-0.13, 0.12, 0.1), Vector3(0.13, 0.12, 0.1), Vector3(0.17, -0.25, 0.17), Vector3(-0.17, -0.25, 0.17), Vector3.BACK)
	head.quad("shmagh", Vector3(0.13, 0.12, 0.1), Vector3(-0.13, 0.12, 0.1), Vector3(-0.17, -0.25, 0.17), Vector3(0.17, -0.25, 0.17), Vector3.FORWARD)
	head.color = Color("111111")
	for ring in 2:
		var y := 0.17 + ring * 0.025
		var r := 0.118 - ring * 0.004
		for i in 14:
			var a0 := TAU * i / 14.0
			var a1 := TAU * (i + 1) / 14.0
			head.beam("hair", Vector3(cos(a0) * r, y, sin(a0) * r + 0.01), Vector3(cos(a1) * r, y, sin(a1) * r + 0.01), 0.018)


func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var p := Node3D.new()
	p.position = pos
	parent.add_child(p)
	return p


func _mesh(parent: Node3D, cache_key: String, mb: MeshBuilder) -> void:
	var m: ArrayMesh = _cache.get(cache_key)
	if m == null:
		m = mb.commit()
		_cache[cache_key] = m
	var mi := MeshInstance3D.new()
	mi.mesh = m
	parent.add_child(mi)


# --- animation -------------------------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	if _hips == null:
		return
	# Rig front is -Z, so a positive X rotation swings a hanging limb forward.
	match pose:
		"sit":
			_hips.position.y = 0.5
			_leg_l.rotation = Vector3(1.5, 0, 0)
			_leg_r.rotation = Vector3(1.5, 0, 0)
			_knee_l.rotation.x = -1.5
			_knee_r.rotation.x = -1.5
			_arm_l.rotation = Vector3(0.35, 0, 0.05)
			_arm_r.rotation = Vector3(0.6 + sin(_t * 0.7) * 0.15, 0, -0.05)
			_elbow_r.rotation.x = 0.9
			_elbow_l.rotation.x = 0.6
			_torso.rotation.x = -0.05
			_head.rotation.y = sin(_t * 0.4) * 0.4
			if _skirt:
				_skirt.rotation.x = 1.2
			return
		"drive":
			_hips.position.y = 0.5
			_leg_l.rotation.x = 1.35
			_leg_r.rotation.x = 1.35
			_knee_l.rotation.x = -1.2
			_knee_r.rotation.x = -1.2
			_arm_l.rotation = Vector3(1.1, 0, -0.15)
			_arm_r.rotation = Vector3(1.1 + sin(_t * 0.9) * 0.05, 0, 0.15)
			_elbow_l.rotation.x = 0.5
			_elbow_r.rotation.x = 0.5
			_head.rotation.y = sin(_t * 0.3) * 0.25
			if _skirt:
				_skirt.rotation.x = 1.1
			return
		"wave":
			_arm_r.rotation = Vector3(0, 0, 2.6 + sin(_t * 8.0) * 0.35)
			_elbow_r.rotation.x = 0.3
		"phone":
			_arm_r.rotation = Vector3(0.3, 0, 0.5)
			_elbow_r.rotation.x = 2.2
		"carry":
			_arm_l.rotation.x = 0.9
			_arm_r.rotation.x = 0.9
			_elbow_l.rotation.x = 0.3
			_elbow_r.rotation.x = 0.3
		"offer":
			_arm_r.rotation.x = 1.2
			_elbow_r.rotation.x = 0.4
	var amp := clampf(speed / 1.3, 0.0, 1.4)
	_phase += delta * speed * 4.4
	var s := sin(_phase)
	_leg_l.rotation.x = s * 0.5 * amp
	_leg_r.rotation.x = -s * 0.5 * amp
	# Knees fold backward (shin swings to +Z).
	_knee_l.rotation.x = -maxf(0.0, -cos(_phase)) * 0.7 * amp
	_knee_r.rotation.x = -maxf(0.0, cos(_phase)) * 0.7 * amp
	if pose not in ["carry", "offer"]:
		_arm_l.rotation.x = -s * 0.45 * amp
		_elbow_l.rotation.x = 0.15 + 0.2 * amp
	if pose not in ["wave", "phone", "carry", "offer"]:
		_arm_r.rotation.x = s * 0.45 * amp
		_elbow_r.rotation.x = 0.15 + 0.2 * amp
		_arm_r.rotation.z = 0.06
	_arm_l.rotation.z = -0.06
	_hips.position.y = 0.95 + absf(cos(_phase)) * 0.025 * amp - (1.0 - amp) * 0.0
	_torso.rotation.x = -0.04 * amp + sin(_t * 1.6) * 0.01
	_head.rotation.x = 0.03 * amp
	if pose == "offer":
		# Bend down to the car window, look up at the passenger.
		_torso.rotation.x -= 0.32
		_head.rotation.x = 0.35
	if _skirt:
		_skirt.rotation.x = s * 0.06 * amp
