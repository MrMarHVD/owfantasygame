class_name Catacomb
extends Node3D
## One persistent complex per entrance. Lay out the whole site first so
## doors, patrols and the survey agree before the player descends.

var plan: CatacombPlan
var garrison := Node3D.new()
var chambers: Dictionary[Vector2i, Node3D] = {}
var _queue: Array[Vector2i] = []
var _started := false
var _phase := 0


func build(site_seed: int) -> void:
	plan = CatacombPlan.new(site_seed)
	# Weapons, ragdolls and projectiles expect an untransformed host.
	garrison.name = "Garrison"
	garrison.top_level = true
	garrison.add_to_group(&"oreic_defenders")
	add_child(garrison)
	garrison.global_transform = Transform3D.IDENTITY
	_queue.assign(plan.distances(Vector2i.ZERO).keys())
	_active(false)
	set_process(false)


func _active(enabled: bool) -> void:
	visible = enabled
	garrison.process_mode = PROCESS_MODE_INHERIT if enabled else PROCESS_MODE_DISABLED


## Keep the approach cheap. Build in breadth-first order across frames
## during the approach, retaining looted chests and fallen guards on exit.
func visit(feet: Vector3) -> float:
	var p := to_local(feet)
	var stairs := absf(p.x) < 2.7 and p.z <= 0 and p.z >= -36.0 \
			and p.y < 3.95 + p.z * (16.0 / 36.0)
	var inside := p.z < -36.0 and p.z > -118.0 and absf(p.x) < 42 and p.y < -8.4
	if not _started and (p.length() < 7.5 or inside or stairs):
		_started = true
		set_process(true)
	# Also accommodate debug flight or teleportation straight into the vault.
	if inside and not _queue.is_empty():
		while not _queue.is_empty():
			_excavate()
	var occupied := inside or stairs or (p.z > 0.0 and p.length() < 4.0)
	if occupied != visible:
		_active(occupied)
	if not occupied:
		return 0.0
	return smoothstep(0.5, 13.0, -p.z)


func _process(_delta: float) -> void:
	if not _queue.is_empty():
		_excavate()
	if _queue.is_empty():
		set_process(false)


func _excavate() -> void:
	var info := plan.rooms[_queue[0]]
	var key := info.seed_value
	if _phase == 0:
		var shell := Node3D.new()
		shell.name = "%s_%d" % [String(info.kind).capitalize(), chambers.size()]
		shell.position = info.center
		add_child(shell)
		chambers[info.cell] = shell
		CatacombVault.build(shell, key, info.kind, info.doors)
		CatacombLamps.build(shell, key, info.kind, info.doors)
		CatacombSeep.build(shell, key, info.kind, info.doors)
		_phase = 1
		return
	var room := chambers[info.cell]
	if _phase == 1:
		CatacombRemains.build(room, key, info.kind, info.doors)
		CatacombDecay.build(room, key, info.kind, info.doors)
		CatacombBedrock.build(room, key, info.kind, info.doors)
		_phase = 2
		return
	_phase = 0
	_queue.pop_front()
	if info.kind in [&"lab", &"archive"]:
		CatacombWorkshop.build(room, garrison, key, info.kind)
	else:
		CatacombBurials.build(room, key, info.kind)
	if info.kind == &"crypt":
		CatacombSleeper.install(room, garrison, key)
	elif info.kind == &"treasury":
		var coffer := RuinChest.new()
		coffer.name = "GraveGoods"
		coffer.position = Vector3(3.5, 0, -3.5)
		coffer.rotation.y = -PI * .25
		coffer.setup(key, {})
		room.add_child(coffer)
	if info.guard:
		var guard := FighterSpawner.make_fighter(info.guard, key, key ^ 0x8c12) as FactionFighter
		guard.name = "Watch%d" % chambers.size()
		guard.faction = &"skeleton"
		guard.position = room.to_global(Vector3(0, .06, .4))
		garrison.add_child(guard)
		ArmorLoadout.outfit(guard)
