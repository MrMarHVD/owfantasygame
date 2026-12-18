extends SceneTree
## godot --headless -s res://tests/aptyne_summon_timing.gd

var _failed := false


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error(message)


func _initialize() -> void:
	var summon := AptyneSummon.new()
	var reference := RandomNumberGenerator.new()
	summon._rng.seed = 9257
	reference.seed = 9257
	summon.advance(30.0, false)
	for fps in [30, 60, 120]:
		for frame in 10 * fps - 1:
			summon.advance(1.0 / fps, true)
		_check(summon._rng.state == reference.state, "Early roll at %d FPS" % fps)
		summon.advance(1.0 / fps, true)
		_check(summon.take_roll() == (reference.randf() < 0.30), "Wrong outcome at %d FPS" % fps)
		_check(summon._rng.state == reference.state, "Expected one roll at ten seconds")

	# Vary when the caster finishes its current spell. No rerolls or drift.
	for i in 1000:
		summon.advance(10.0 - 1.25 if i else 10.0, true)
		var expected := reference.randf() < 0.30
		summon.advance(1.25, true)
		if summon.take_roll() != expected or summon._rng.state != reference.state:
			_check(false, "Roll %d differed from the seeded 30 percent sequence" % i)
			break
		_check(not summon.take_roll(), "A successful roll must be consumed once")

	# Ending an encounter discards its remaining time and any unspent success.
	summon.advance(0.0, false)
	for i in 100:
		summon.advance(10.0, true)
		if reference.randf() < 0.30:
			break
	summon.advance(6.0, true)
	summon.advance(0.1, false)
	summon.advance(9.9, true)
	_check(not summon.take_roll() and summon._rng.state == reference.state, "Roll carried into a new battle")
	quit(int(_failed))
