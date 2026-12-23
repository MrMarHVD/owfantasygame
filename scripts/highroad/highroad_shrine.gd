extends CityMesh
## The pilgrim shrine uses the town's blue and gilt sun, cut into a drum of
## local stone. +Z points out of the alcove. All heights in metres.

const SPRING := 1.84
const COLUMN := .80
const HUB := Vector3(0, 1.655, .055)
const SIDES := [-1., 1.]
const STONES := [&"limestone", &"sand", &"limestone", &"cream"]
const CUTS := 13

var _rng := RandomNumberGenerator.new()
var _altar: Transform3D


func build(site: Transform3D) -> ShaderMaterial:
	_altar = site
	frame = site
	_rng.seed = HighroadPlan.SEED + 212
	_masonry()
	_arch()
	for side: float in SIDES:
		_column(side)
	_sun()
	_votives()
	_ivy()
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://assets/shaders/highroad_shrine.gdshader")
	paint.set_shader_parameter("stone", preload("res://assets/textures/terrain/mossy_rock_diff_2k.jpg"))
	paint.set_shader_parameter("grain", preload("res://assets/textures/terrain/mossy_rock_nor_gl_2k.jpg"))
	paint.set_shader_parameter("moss", preload("res://assets/textures/terrain/leafy_grass_diff_2k.jpg"))
	paint.set_shader_parameter("origin", site.origin)
	paint.set_shader_parameter("moisture", HighroadPlan.moisture(site.origin.x, site.origin.z))
	paint.set_shader_parameter("along", site.basis.x)
	return paint


## Dressed courses with broken arrises. Cut a different corner on each
## block, then inset its raised top and bottom faces.
func _slab(center: Vector3, size: Vector3, mat: StringName) -> void:
	var cut := minf(.028, size.y * .23)
	var edge := PackedVector3Array()
	for i in 4:
		var x := (1. if i in [1,2] else -1.) * size.x * .5
		var z := (1. if i >= 2 else -1.) * size.z * .5
		var a := Vector3(x - signf(x) * cut * _rng.randf_range(.8, 2.), 0, z)
		var b := Vector3(x, 0, z - signf(z) * cut * _rng.randf_range(.8, 2.))
		edge.append(b if i % 2 == 0 else a)
		edge.append(a if i % 2 == 0 else b)
	var old := PackedVector3Array()
	for j in 4:
		var y := (1. if j > 1 else -1.) * (size.y * .5 - (cut if j in [1,2] else 0.))
		var ring := PackedVector3Array()
		for p in edge:
			var inset := cut * _rng.randf_range(.65,1.18) if j in [0,3] else 0.
			ring.append(center + p + Vector3(-signf(p.x)*inset, y, -signf(p.z)*inset))
		for i in 8:
			if j > 0:
				quad(old[i-1], ring[i-1], ring[i], old[i], mat)
			if j == 0:
				tri(center + Vector3.UP * y, ring[i-1], ring[i], mat)
			if j == 3:
				tri(center + Vector3.UP * y, ring[i], ring[i-1], mat)
		old = ring


func _masonry() -> void:
	collider(Vector3(0,.285,0), Vector3(2.,1.1,1.13))
	collider(Vector3(0,1.53,0), Vector3(1.9,1.4,.91))
	collider(Vector3(0,2.41,0), Vector3(1.44,.42,.91))
	_slab(Vector3(0,-.008,0), Vector3(2.15,.47,1.27), &"mortar")
	_slab(Vector3(0,.247,0), Vector3(2.04,.118,1.16), &"sand")
	for i in 3:
		_slab(Vector3((i-1)*.637,.487,0), Vector3(.641,.378,1.05), STONES[i])
	_slab(Vector3(0,.689,0), Vector3(1.984,.092,1.146), &"mortar")
	_slab(Vector3(0,.78,.026), Vector3(2.119,.14,1.24), &"limestone")
	for i in 4:
		var cut := .24 if i%2 else -.41
		for edge in [Vector2(-.97,cut), Vector2(cut,.97)]:
			_slab(Vector3((edge.x+edge.y)*.5,.968 + .249*i,-.264),
					Vector3(edge.y-edge.x+.006,.252,.585), STONES[_rng.randi()%4])
	for i in 3:
		_rosette(Vector3((i-1)*.637,.49,.52), .13)


func _dir(angle: float) -> Vector3:
	return Vector3(cos(angle),sin(angle),0)


## Each profile is a section in radius and depth, swept about the local Z
## axis. A partial sweep closes the exposed ends of one arch stone.
func _sweep(p: Vector3, path: Array, mat: StringName, sides: int, start := 0., end := TAU) -> void:
	var a := _dir(start)
	for j in sides:
		var b := _dir(lerpf(start,end,float(j+1)/sides))
		for k in range(1,path.size()):
			var prev: Vector2 = path[k-1]
			var cur: Vector2 = path[k]
			var u := p + a * prev.x + Vector3.BACK * prev.y
			var v := p + a * cur.x + Vector3.BACK * cur.y
			var w := p + b * cur.x + Vector3.BACK * cur.y
			var t := p + b * prev.x + Vector3.BACK * prev.y
			if prev.x == 0.:
				tri(u,v,w,mat)
			elif cur.x == 0.:
				tri(u,v,t,mat)
			else:
				quad(u,v,w,t,mat)
			if end-start < TAU and path[0] == path[-1]:
				var mid := Vector2(path[0]).lerp(path[path.size()/2],.5)
				if j == 0:
					tri(p + a * mid.x + Vector3.BACK * mid.y, v, u, mat)
				if j == sides-1:
					tri(p + b * mid.x + Vector3.BACK * mid.y, t, w, mat)
		a = b


func _bead(p: Vector3, radius: float, thickness: float, mat: StringName, sides: int, arc := TAU) -> void:
	_sweep(p,[Vector2(radius-thickness,-thickness),Vector2(radius-thickness,.1*thickness),
			Vector2(radius,thickness),Vector2(radius+thickness,.1*thickness),
			Vector2(radius+thickness,-thickness)],mat,sides,0,arc)


func _rosette(p: Vector3, r: float) -> void:
	_bead(p,r,r*.092,&"mortar",24)
	for i in 8:
		var axis := _dir(i*PI/4.)
		var side := axis.cross(Vector3.BACK)*r*.18
		var base := p+axis*r*.15
		var tip := p+axis*r*.91
		var m := p+axis*r*.58
		var ridge := m+Vector3.BACK*r*.25
		quad(base,m+side,tip,ridge,&"trim")
		quad(base,ridge,tip,m-side,&"limestone")
	ball(p,Vector3.ONE*r*.24,&"sand",10,5)


func _arch() -> void:
	var p := Vector3.UP*SPRING
	# Recessed back and dark bed behind the radiating joints.
	_sweep(p,[Vector2(0,.015), Vector2(.965,.015), Vector2(.965,-.536),
			Vector2(0,-.536)],&"mortar",32,0,PI)
	_sweep(p,[Vector2(.658,.427),Vector2(.967,.427),Vector2(.967,.01),
			Vector2(.658,.01),Vector2(.658,.427)],&"shadow",39,0,PI)
	for i in CUTS:
		var key := i == CUTS/2
		var a := PI*i/CUTS
		var b := PI*(i+1)/CUTS
		var face := .505 if key else _rng.randf_range(.455,.483)
		var inner := .583 if key else .639
		var outer := 1.086 if key else _rng.randf_range(.982,1.009)
		var mat: StringName = &"trim" if key else STONES[_rng.randi()%4]
		_sweep(p,[Vector2(inner,.025),Vector2(inner,face-.022),Vector2(inner+.025,face),
				Vector2(outer-.022,face),Vector2(outer,face-.023),Vector2(outer,-.52),
				Vector2(outer-.025,-.55),Vector2(inner,-.55),Vector2(inner,.025)],
				mat,4,a+.003,b-.003)
		_rosette(p + _dir((a+b)*.5)*.815 + Vector3.BACK*face,.124 if key else .066)
		# Individual slate coping stones project in front and behind.
		var edge := 1.056 + _rng.randf_range(-.011,.011)
		if not key:
			_sweep(p,[Vector2(.976,.526),Vector2(edge-.016,.526),Vector2(edge,.499),
					Vector2(edge,-.589),Vector2(.976,-.596),Vector2(.976,.526)],
					&"slate" if i%3 else &"slate_light",4,a+.004,b-.004)
	_bead(p+Vector3.BACK*.463,.677,.031,&"sand",52,PI)
	_bead(p+Vector3.BACK*.469,.724,.014,&"gold",52,PI)
	_bead(p+Vector3.BACK*.463,.925,.03,&"sand",52,PI)
	_bead(p+Vector3.BACK*.44,.639,.029,&"mortar",52,PI)


func _column(side: float) -> void:
	var base := Vector3(COLUMN*side,.85,.288)
	for y: float in [0., .922]:
		_slab(base + Vector3.UP*(y+.034),Vector3(.409,.069,.418),&"limestone")
	frame = _altar * Transform3D(Basis(Vector3.RIGHT,-PI/2),base)
	# Shaft and paired collars are turned about a vertical axis.
	_sweep(Vector3.ZERO,[Vector2(.18,.937),Vector2(.18,.893),Vector2(.161,.882),
			Vector2(.111,.783),Vector2(.115,.75),Vector2(.096,.733),Vector2(.105,.223),
			Vector2(.128,.195),Vector2(.126,.158),Vector2(.18,.113),Vector2(.182,.074),
			Vector2(.166,.06)],&"limestone",24)
	for y: float in [.146,.217,.739,.794,.891]:
		var ring := Vector3.BACK*y
		var r := .145 if y == .146 else .124
		_bead(ring,.167 if y == .891 else r,.018,&"sand",24)
	_bead(Vector3.BACK*.772,.114,.008,&"gold",24)
	frame = _altar
	for i in 12:
		var radial := Vector3(cos(TAU*i/12),0,sin(TAU*i/12))
		var stalk := base + Vector3.UP*.21 + radial*.123
		cylinder(stalk, base+Vector3.UP*.745+radial*.093,.014,.012,&"trim",6)
		var foot := base+Vector3.UP*.785+radial*.106
		var tip := base+Vector3.UP*.884+radial*.181
		cylinder(foot,tip,.012,.028,&"sand",6)
		ball(tip,Vector3.ONE*.031,&"trim",8,4)


func _sun() -> void:
	_sweep(HUB,[Vector2(0,.014),Vector2(.53,.014),Vector2(.553,.055),Vector2(.58,.052),
			Vector2(.609,.014),Vector2(.609,-.048)],&"sand",56)
	_sweep(HUB,[Vector2(0,.051),Vector2(.478,.042),Vector2(.504,.016),
			Vector2(.512,.009)],&"navy",64)
	_bead(HUB+Vector3.BACK*.05,.475,.01,&"gold",64)
	_bead(HUB+Vector3.BACK*.038,.502,.017,&"iron",64)
	_bead(HUB+Vector3.BACK*.039,.52,.01,&"gold",64)
	_bead(HUB+Vector3.BACK*.057,.575,.017,&"trim",64)
	for i in 48:
		var axis := _dir(i*PI/24.)
		ball(HUB + axis*.549 + Vector3.BACK*.055,Vector3.ONE*.016,&"gold",7,4)
		if i%3 != 0:
			cylinder(HUB+axis*.387+Vector3.BACK*.037,HUB+axis*.464+Vector3.BACK*.045,
					.009,.003,&"gold",5)
	# Every other ray curls like the flame of an oil lamp. A separate
	# bevel along the crest keeps the relief legible from a grazing angle.
	for i in 16:
		var n := _dir(i*PI/8.)
		var tangent := n.cross(Vector3.BACK)
		var long_ray := i%2 == 0
		var previous := PackedVector3Array()
		for j in 9:
			var t := j/8.
			var curl := 0. if long_ray else sin(t*TAU)*.024
			var axis := HUB + n*lerpf(.129,.46 if long_ray else .351,t) + tangent*curl
			var width := lerpf(.032,.002,t) * (1. + .43*sin(t*TAU))
			var ridge := axis + Vector3.BACK*lerpf(.132,.063,t)
			var rim := axis + Vector3.BACK*.061
			var row := PackedVector3Array([rim+tangent*width-Vector3.BACK*.02,
					rim+tangent*width, ridge+tangent*width*.11, ridge-tangent*width*.11,
					rim-tangent*width,rim-tangent*width-Vector3.BACK*.02])
			if j:
				for k in 5:
					quad(previous[k],row[k],row[k+1],previous[k+1],&"gold")
			previous = row
	_bead(HUB+Vector3.BACK*.104,.148,.025,&"iron",40)
	_bead(HUB+Vector3.BACK*.121,.131,.013,&"gold",40)
	var boss_start := vertices.size()
	_sweep(HUB,[Vector2(0,.201),Vector2(.032,.2),Vector2(.061,.19),Vector2(.089,.176),
			Vector2(.107,.157),Vector2(.119,.134),Vector2(.121,.105)],&"gold",40)
	# The burnished boss alone is smooth. Preserve sharp highlights along
	# the cast rays and the beadwork immediately around the boss.
	var center := frame * (HUB + Vector3.BACK*.078)
	for i in range(boss_start,vertices.size()):
		normals[i] = (vertices[i] - center).normalized()
	for i in 24:
		ball(HUB+_dir(i*PI/12.)*.148+Vector3.BACK*.123,Vector3.ONE*.009,&"gold",7,4)


func _votives() -> void:
	for side: float in SIDES:
		# Leave the centre clear where pilgrims set down small offerings.
		# Pack the broad saucers apart, then tuck the stubs into the gaps.
		var group := [Vector2(.21,.18),Vector2(.33,.25),Vector2(.43,.16),
				Vector2(.18,.37),Vector2(.278,.438),Vector2(.44,.42)] if side < 0. else [
				Vector2(.225,.31),Vector2(.356,.149),Vector2(.435,.39),
				Vector2(.434,.251),Vector2(.174,.144),Vector2(.315,.488)]
		for i in group.size():
			var spot: Vector2 = group[i]
			var p := Vector3(side*spot.x,.848,spot.y)
			var h := _rng.randf_range(.038,.173) + (.078 if i < 3 else 0.)
			var r := _rng.randf_range(.022,.037)
			if i == 4 or (i == 2 and side < 0.):
				r = .042 if i == 4 else .03
				h = .029 if side > 0 else .041
			if i in [0,3,5]:
				frame = _altar * Transform3D(Basis(Vector3.RIGHT,-PI/2),p)
				_sweep(Vector3.ZERO,[Vector2(0,.009), Vector2(.044,.009),
						Vector2(.061,.02),Vector2(.062,.012),Vector2(.034,.001),
						Vector2(0,.001)],&"iron",16)
				_bead(Vector3.BACK*.018,.061,.003,&"gold",16)
				frame = _altar
				p.y += .009
			var tip := p+Vector3.UP*h+Vector3(.01*side*sin(i*5.),0,.007*cos(i*3.))
			cylinder(p,tip,r,r*.94,&"linen",14)
			for j in 4:
				var wax := p+_dir(TAU*j/4.).rotated(Vector3.RIGHT,PI*.5)*r*.8
				ball(wax,Vector3(.022,.008,.021),&"linen",6,3)
			cylinder(tip,tip+Vector3.UP*.018,.0026,.002,&"shadow",6)
			for j in 4:
				var angle := _rng.randf_range(0,TAU)
				var drop := Vector3(cos(angle),0,sin(angle))*r*.9
				var end := tip+drop-Vector3.UP*_rng.randf_range(.009,h*.63)
				cylinder(tip+drop,end,.005,.003,&"linen",5)
				ball(end,Vector3(.004,.007,.004),&"linen",5,3)
			if h < .045:
				continue
			var light := tip + Vector3.UP*.013
			var bend := Vector3(.006,.048,.002)
			cylinder(light,light+Vector3.UP*.014,.003,.012,&"white",9)
			cylinder(light+Vector3.UP*.014,light+bend,.012,0.,&"white",9)
	for i in 11:
		var coin := Vector3(_rng.randf_range(-.132,.132),.85,_rng.randf_range(.288,.56))
		cylinder(coin,coin+Vector3.UP*(.002+i*.00015),.016,.016,&"gold",12)


## A runner crosses the foot slab, coils around the shaft, then follows
## the arch. Pin the tendrils to the stone even at an oblique angle.
func _ivy() -> void:
	for side: float in SIDES:
		var prev := Vector3(side*.964,-.19,.476)
		var path := PackedVector3Array()
		for j in 10:
			var t := j / 9.
			var x := .87+.151*cos(t*5.3+side)
			var z := .58 + .058*cos(t*6.)
			path.append(Vector3(side*x,.09+t*.74,z))
		for j in 14:
			var t := float(j)/13.
			var a := .65 + 1.21 * sin(t*TAU+side)
			var radius := .125 + .078 * pow(2.*t-1.,4.)
			path.append(Vector3(side*(COLUMN+radius*sin(a)),.85+t*.98,.288+radius*cos(a)))
		for j in 11:
			var angle := (j/10.) * (.99 if side < 0 else .54)
			var r := .968 + .064*sin(j*.73)
			path.append(Vector3(side*r*cos(angle),SPRING+r*sin(angle),.515+.023*cos(j)))
		if side < 0.:
			var trail := path[-3]
			for j in 9:
				var tip := trail + Vector3(-.026+.033*sin(j*1.58),-.066,.007)
				cylinder(trail,tip,.006,.005,&"bark",5)
				var end := tip+Vector3(.169 if j%2 else -.159,-.113,.063)
				var w := Vector3(.043,.074,.04*sin(j))
				card(tip-w,tip+w,end+w,end-w,&"sprig")
				trail = tip
		for j in path.size():
			var node := path[j]
			var t := j / float(path.size())
			cylinder(prev,node,.014-.009*t,.011-.008*t,&"bark",5)
			for k in 3:
				var direction := Vector3(.19 if k%2 else -.18,_rng.randf_range(-.179,.078),.064)
				var w := Vector3.UP.cross(direction).normalized()*.112
				w = w.rotated(direction.normalized(),_rng.randf_range(-1.47,1.47))
				var point := prev.lerp(node,k*.37)
				card(point-w,point+w,point+w+direction,point-w+direction,&"bramble" if k else &"sprig")
			prev = node
