class_name CatacombRemains
extends RefCounted
## The unquiet guards have real rigs. These older dead are motionless,
## so all occupied niches in one chamber share a pair of instanced meshes.

const BODY := preload("res://assets/models/characters/catacomb_dead.res")
const SKULL := preload("res://assets/models/characters/ossuary_skull.res")
const LINEN := [&"soil", &"mortar", &"cobble_dark", &"walnut"]

static var _material: ShaderMaterial
var _rng := RandomNumberGenerator.new()
var _m := CityMesh.new()
var _bodies: Array[Transform3D] = []
var _skulls: Array[Transform3D] = []


static func build(room: Node3D, site_seed: int, kind: StringName, doors: int) -> void:
	var remains := CatacombRemains.new()
	remains._arrange(room, site_seed, kind, doors)
	remains._instances(room, "Interments", BODY, remains._bodies)
	remains._instances(room, "Relics", SKULL, remains._skulls)


func _instances(room: Node3D, label: String, shape: ArrayMesh, frames: Array[Transform3D]) -> void:
	if frames.is_empty():
		return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = shape
	batch.instance_count = frames.size()
	for i in frames.size():
		batch.set_instance_transform(i, frames[i])
	var view := MultiMeshInstance3D.new()
	view.name = label
	view.multimesh = batch
	view.material_override = _material
	view.visibility_range_end = 32.0
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	room.add_child(view)


func _arrange(room: Node3D, site_seed: int, kind: StringName, doors: int) -> void:
	_rng.seed = hash([site_seed, &"niches"])
	if not _material:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://assets/shaders/catacomb_burial.gdshader")
		_material.set_shader_parameter("rock", preload("res://assets/textures/terrain/mossy_rock_diff_2k.jpg"))
		_material.set_shader_parameter("noise_field", preload("res://assets/textures/player/detail_noise.tres"))
	var walls: Array[int] = []
	for i in 4:
		if (doors & (1 << i)) == 0:
			walls.append(i)
	if walls.is_empty():
		return
	# One honoured dead per chapel. Elsewhere most tall graves were emptied.
	var honoured := -1
	if kind in [&"crypt", &"sanctum", &"chapel", &"vestibule"] or _rng.randf() < .53:
		# Match the first draw in CatacombLamps so the braziers flank this niche.
		var lamps := RandomNumberGenerator.new()
		lamps.seed = site_seed ^ 0xFE42
		honoured = walls[lamps.randi_range(0,walls.size()-1)]
	for side in walls:
		var wall := Transform3D(Basis(Vector3.UP, -PI*.5*side), Vector3.ZERO).translated_local(Vector3.FORWARD*CatacombVault.SIDE)
		_m.frame = wall.translated_local(Vector3(0,.412,-.36))
		if side == honoured:
			var scale := _rng.randf_range(.99, 1.15)
			var figure := _m.frame.rotated_local(Vector3.UP, _rng.randf_range(-.24,.24)).scaled_local(Vector3.ONE*scale)
			_bodies.append(figure)
			_m.frame = figure
			_mantle()
		else:
			_scatter(.39)
		for direction: float in [-1.,1.]:
			# Retainers rest on either side of an intact central burial.
			var retainer := _rng.randi_range(0, CatacombVault.SLOT_Y.size()-1) if side == honoured else -1
			for tier in CatacombVault.SLOT_Y.size():
				var y: float = CatacombVault.SLOT_Y[tier]
				_m.frame = wall.translated_local(Vector3(direction*CatacombVault.SLOT_X, y, 0))
				_slot(kind, tier == retainer)
	if not _m.indices.is_empty():
		_m.instantiate(room, "WindingSheets", _material)


func _slot(kind: StringName, intact: bool) -> void:
	var roll := _rng.randf()
	if intact or roll < (.41 if kind == &"ossuary" else .24):
		var scale := _rng.randf_range(.92, 1.06)
		var side := 1.0 if _rng.randf() < .5 else -1.0
		var facing := Basis(Vector3.BACK*side, Vector3.RIGHT*side, Vector3.UP)
		var feet := Vector3(-.89*scale*side, .098*scale, _rng.randf_range(-.49, -.32))
		_bodies.append(_m.frame * Transform3D(facing.scaled(Vector3.ONE*scale), feet))
		if _rng.randf() < .67:
			_shroud(-.34*side, feet.z, .247, _rng.randf_range(.57,1.0))
	elif roll < .72:
		if _rng.randf() < .5:
			_shroud(_rng.randf_range(-.51,.51), -.33, .025, _rng.randf_range(.56,1.12))
		_m.frame = _m.frame.translated_local(Vector3(0,.014,-.32))
		_scatter(.92)


func _scatter(span: float) -> void:
	if _rng.randf() < .75:
		var head := Vector3(_rng.randf_range(-span,span), .001, _rng.randf_range(-.18,.06))
		_skulls.append(_m.frame * Transform3D(Basis(Vector3.UP, _rng.randf_range(-2.,2.)), head))
	for i in _rng.randi_range(2, 5):
		var center := Vector3(_rng.randf_range(-span+.12,span-.12), .018, _rng.randf_range(-.15,.18))
		var axis := Vector3.RIGHT.rotated(Vector3.UP, _rng.randf_range(-1.,1.))
		var tip := axis * _rng.randf_range(.086,.21)
		_m.cylinder(center-tip, center+tip, .014,.01, &"sand", 5)
		for end in [center-tip, center+tip]:
			_m.ball(end, Vector3(.023,.021,.024), &"sand", 5, 3)


## Shredded winding sheet rides over the legs and spills across the chipped lip.
func _shroud(center: float, depth: float, height: float, width: float) -> void:
	var dye: StringName = LINEN[_rng.randi_range(0, LINEN.size()-1)]
	var previous := PackedVector3Array()
	for i in 25:
		var t := i / 24.0
		var crease := .014*sin(t*36.) + .008*sin(t*54.)
		var h := height*(.95+.12*sin(5.*t)) + crease
		var tear := _rng.randf_range(.067,.197) + .05*sin(t*16.)
		var x := center + (t-.5)*width
		var edge := .238 + .027*sin(11.*t)
		var line := PackedVector3Array([
			Vector3(x,.007,depth-.36), Vector3(x,h,depth-.156),
			Vector3(x,h+.019,depth+.086), Vector3(x,.023+crease*.35,.061),
			Vector3(x,.009+crease*.45,edge), Vector3(x+.014,-.048,edge+.02+crease),
			Vector3(x-.009,-tear,edge+.014+crease)])
		if i:
			for j in range(1,line.size()):
				if j == line.size()-1 and _rng.randf() < .21:
					continue
				_m.quad(previous[j-1], previous[j], line[j], line[j-1], dye)
		previous = line


## A rotting burial cloak falls behind the arms in fluted, torn strips.
func _mantle() -> void:
	var previous := PackedVector3Array()
	var dye := &"soil" if _rng.randf() < .6 else &"slate"
	for i in 31:
		var t := (i-15)/15.0
		var fold := .014*sin(t*28.) + .017*cos(t*19.)
		var edge := absf(t)
		var line := PackedVector3Array([
			Vector3(.217*t,1.489-.024*edge+.3*fold,.097*edge),
			Vector3(.246*t,1.505-.04*edge+fold*.28,-.038+.059*edge),
			Vector3(.288*t,1.436-.02*edge,-.103+.13*edge+fold),
			Vector3(.296*t,1.35,-.151+.105*edge+fold),
			Vector3(.281*t,1.24,-.173+.134*edge+fold),
			Vector3(.267*t,.88,-.155+.152*edge+fold),
			Vector3(.279*t,.665+.045*edge,-.16+.166*edge+fold),
			Vector3(.295*t+fold*.38,_rng.randf_range(.22,.58),-.147+.137*edge+fold)])
		if i:
			for j in range(1,line.size()):
				if j == line.size()-1 and _rng.randf()<.18:
					continue
				_m.quad(previous[j-1],previous[j],line[j],line[j-1],dye)
		previous = line
