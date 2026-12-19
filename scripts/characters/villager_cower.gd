extends HumanoidPose
## Fold over the sneak stance, letting the gait keep both feet planted.
## Solve the arms against the moving head so the hands stay on the temples.

var _animator: AnimationTree
var _weight := 0.0
var _time := 0.0


func _init(rig: Skeleton3D) -> void:
	super(rig)
	_animator = rig.get_node("../AnimationTree")


func update(delta: float, cowering: bool) -> void:
	if _weight == 0.0:
		if not cowering or delta <= 0.0:
			return
		_time = 0.0
		_animator.mixer_applied.connect(_cover)
	_weight = move_toward(_weight, 1.0 if cowering else 0.0, delta * (3.6 if cowering else 1.9))
	if _weight == 0.0:
		_animator.mixer_applied.disconnect(_cover)
		return
	_time += delta


## Let the death reaction take the last posed frame without further overlays.
func cancel() -> void:
	_weight = 0.0
	if _animator.mixer_applied.is_connected(_cover):
		_animator.mixer_applied.disconnect(_cover)


func _cover() -> void:
	var amount := smoothstep(0.0, 1.0, _weight)
	var breath := sin(_time * 5.3)
	var tremor := sin(_time * 33.0) * maxf(0.0, sin(_time * 3.7))
	_pitch("Spine", -.14 * amount)
	_pitch("Chest", (.15 + .012 * breath) * amount)
	_pitch("UpperChest", .10 * amount)
	_pitch("Neck", (.25 + .015 * tremor) * amount)
	_pitch("Head", (.76 + .035 * breath) * amount)
	_arm("Left", 1.0, amount, tremor)
	_arm("Right", -1.0, amount, tremor)


func _pitch(bone: String, angle: float) -> void:
	_orient(bone, Basis(Vector3.RIGHT, angle) * _global(bone).basis.orthonormalized())


func _arm(side: String, sign_x: float, amount: float, tremor: float) -> void:
	var upper := side + "UpperArm"
	var lower := side + "LowerArm"
	var hand := side + "Hand"
	var head := _global("Head").orthonormalized()
	var wrist := head * Vector3(.121 * sign_x, .107 + .012 * sign_x, .05)
	var upper_basis := _global(upper).basis.orthonormalized()
	var lower_basis := _global(lower).basis.orthonormalized()
	var palm := _global(hand).basis.orthonormalized()
	var pole := Vector3(sign_x * (.12 + .035 * tremor), -1, .48)
	_solve(upper, lower, wrist, pole)
	# Roll the sleeve and forearm together about the elbow hinge. A shortest
	# arc from the rest pose alone twists the wrist as it turns up.
	var a := _global(upper).basis.y.normalized()
	var b := _global(lower).basis.y.normalized()
	var hinge := a.cross(b).normalized()
	_orient(upper, upper_basis.slerp(Basis(hinge, a, hinge.cross(a)), amount))
	var lift := Basis(Vector3.LEFT, Vector3.BACK, Vector3.UP)
	_orient(lower, _lift(lower_basis, lift, Basis(hinge, b, hinge.cross(b)), amount))
	var fingers := (head.basis * Vector3(-.36 * sign_x, .35, -.86)).normalized()
	var inward := head.basis * Vector3(-sign_x, -.55, 0)
	var x := inward.slide(fingers).normalized() * sign_x
	var rest := Basis(Vector3(-.848, -.53 * sign_x, 0), Vector3(.53 * sign_x, -.848, 0), Vector3.BACK)
	var cover := Basis(x, fingers, x.cross(fingers)).orthonormalized()
	var grip := rest.orthonormalized().transposed() * PlayerRig.rest_global(hand).basis
	_orient(hand, _lift(palm, lift * grip, cover * grip, amount))


## Pass through an upright thumb and forward reach so neither wrist flips
## when the palm is facing almost opposite its final direction.
func _lift(start: Basis, guide: Basis, finish: Basis, amount: float) -> Basis:
	return start.slerp(guide, amount).slerp(guide.slerp(finish, amount), amount)
