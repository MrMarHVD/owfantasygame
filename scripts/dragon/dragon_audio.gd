class_name DragonAudio
extends Node3D
## Attach to the grounded root. Motion drives the one-shot events, and the
## jaw socket supplies the moving source for the throat and continuous flame.

const RATE := 16000
const FIRE_FADE := 0.16
static var _task := -1
static var _bank: Dictionary[StringName, AudioStreamWAV] = {}

var _jaw := Node3D.new()
var _jet := AudioStreamPlayer3D.new()
var _pressure := 0.0
var _pitch := 1.0
var _rng := RandomNumberGenerator.new()
var _pending: Array[Callable] = []


static func prewarm() -> void:
	if _task >= 0 or not _bank.is_empty() or AudioServer.get_driver_name() == "Dummy":
		return
	# The worker only writes the shared samples, never scene nodes. Keep
	# shutdown safe even if the last dragon vanishes before baking finishes.
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.tree_exiting.connect(_finish, CONNECT_ONE_SHOT)
	_task = WorkerThreadPool.add_task(_synthesize, false, "Dragon calls")


static func _finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


static func _loaded() -> bool:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return false
		_finish()
	return not _bank.is_empty()


func _ready() -> void:
	prewarm()
	_pitch = _rng.randf_range(0.91, 1.03)
	_jaw.position = Vector3(0, 6.5, 10.0)
	add_child(_jaw)
	_jaw.add_child(_jet)
	_jet.unit_size = 20.0
	_jet.max_distance = 105.0
	_jet.max_db = -7.0
	_jet.volume_db = -80.0


func advance(delta: float, mouth: Vector3, strength: float) -> void:
	_jaw.global_position = mouth
	if not _jet.stream:
		if not _loaded():
			return
		_jet.stream = _bank[&"jet"]
		for event in _pending:
			event.call()
		_pending.clear()
	_pressure = move_toward(_pressure, clampf(strength, 0, 1), delta / FIRE_FADE)
	if _pressure <= 0.0:
		if _jet.playing:
			_jet.stop()
		return
	_jet.volume_db = linear_to_db(_pressure) - 4.0
	_jet.pitch_scale = (0.74 + _pressure * 0.31) * _pitch
	if not _jet.playing:
		_jet.play(_rng.randf_range(0.0, _jet.stream.get_length() * 0.9))


func wingbeat() -> void:
	for side in [-1, 1]:
		_sound(&"wing", Vector3(8.0 * side, 6.5, 0), -8, 22)


func footfall(side := 0.0, fore := true) -> void:
	var at := Vector3(side * 1.8, 0.2, 1.8 if fore else -6.0)
	_sound(&"weight", at, -8 if fore else -6, 13, 1.06 if fore else 0.88, true)


func lift_off() -> void:
	_sound(&"impact", Vector3(0, 0.4, -5), -5, 23, 1.14, true)


func land() -> void:
	_sound(&"impact", Vector3(0, 0.4, -2), -2, 27, 0.90, true)


func growl() -> void:
	_sound(&"growl", Vector3.ZERO, -6, 19)


func inhale() -> void:
	_sound(&"inhale", Vector3.ZERO, -6, 18)


func roar() -> void:
	_sound(&"roar", Vector3.ZERO, -3, 30)


func _sound(key: StringName, at: Vector3, db: float, reach: float, rate := 1.0, planted := false) -> void:
	if not _loaded():
		if _task >= 0:
			_pending.append(_sound.bind(key, at, db, reach, rate, planted))
		return
	var voice := AudioStreamPlayer3D.new()
	voice.stream = _bank[key]
	voice.unit_size = reach
	voice.max_distance = reach * 6.0
	voice.pitch_scale = _pitch * rate * _rng.randf_range(0.94, 1.06)
	voice.volume_db = db + _rng.randf_range(-1.4, 0.0)
	voice.max_db = minf(db, -5)
	voice.finished.connect(voice.queue_free)
	if key in [&"roar", &"growl", &"inhale"]:
		_jaw.add_child(voice)
	else:
		add_child(voice)
		voice.position = at
		# Let the previous step die away at the point of contact.
		voice.top_level = planted
	voice.play()


static func _synthesize() -> void:
	_bank[&"weight"] = _impact(false)
	_bank[&"impact"] = _impact(true)
	_bank[&"wing"] = _air(&"wing", 1.21)
	_bank[&"inhale"] = _air(&"inhale", 1.04)
	_bank[&"jet"] = _air(&"jet", 2.75)
	_bank[&"growl"] = _call(false)
	_bank[&"roar"] = _call(true)


## A short overlap of the loop's tail into its head avoids a periodic dip.
static func _wave(data: PackedFloat32Array, overlap := 0) -> AudioStreamWAV:
	var count := data.size() - overlap
	for i in overlap:
		var fade := 0.5 * PI * i / overlap
		data[i] = data[i + count] * cos(fade) + data[i] * sin(fade)
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	for i in count:
		pcm.encode_s16(2 * i, int(31000 * tanh(data[i])))
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = RATE
	wave.data = pcm
	if overlap:
		wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wave.loop_end = count
	return wave


## Contact, compression, then gravel kicked up by the claws.
static func _impact(heavy: bool) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 437 if heavy else 201
	var data := PackedFloat32Array()
	data.resize(int(RATE * (1.28 if heavy else 0.57)))
	var thump := 0.0
	var grit := 0.0
	var bass := 0.0
	var stone := 0.0
	for i in data.size():
		var t := float(i) / RATE
		var time := t * (0.56 if heavy else 1.0)
		var noise := rng.randf_range(-1, 1)
		bass = lerpf(bass, noise, 0.048)
		stone = lerpf(stone, noise, 0.37)
		if rng.randf() < 0.0035:
			grit = rng.randf_range(0.3, 0.83) * exp(-10 * time)
		grit *= 0.969
		thump += TAU / RATE * (50 + 67 * exp(-38 * time) + bass * 55) * (0.79 if heavy else 1.0)
		var ground := sin(thump) + 0.36 * sin(thump * 1.61)
		var mass := ground * exp(-14 * time) + bass * 6.1 * exp(-6.9 * time)
		var debris := (stone - bass) * exp(-16 * time) + noise * grit
		if heavy:
			var scrape := smoothstep(0.025, 0.075, time) * (1.0 - smoothstep(0.085, 0.22, time))
			mass += scrape * (bass * 2.8 + sin(thump * 1.23) * 0.26)
			debris += stone * scrape * 0.31
		data[i] = (mass + debris) * smoothstep(0.0, 0.008, t) * (1 - smoothstep(0.48, 0.57, time))
	return _wave(data)


## Separate bands for the displaced mass of air, turbulent folds and hot hiss.
static func _air(key: StringName, duration: float) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var data := PackedFloat32Array()
	data.resize(int(duration * RATE))
	var jet := key == &"jet"
	var wing := key == &"wing"
	var high := 0.0
	var mid := 0.0
	var low := 0.0
	var rumble := 0.0
	var flutter := 0.0
	var pop := 0.0
	for i in data.size():
		var t := float(i) / data.size()
		var noise := rng.randf_range(-1, 1)
		high = lerpf(high, noise, 0.45)
		mid = lerpf(mid, high, 0.167)
		low = lerpf(low, mid, 0.043)
		rumble = lerpf(rumble, low, 0.012)
		flutter = lerpf(flutter, rng.randf_range(-1, 1), 0.004)
		var air := 6 * (low - rumble) + 1.4 * (mid - low)
		if jet:
			if rng.randf() < 0.0025:
				pop = rng.randf_range(0.1, 0.43)
			pop *= 0.978
			data[i] = (0.82 + 3.5 * flutter) * (air + 0.52 * (high - mid)) + noise * pop
		elif wing:
			# A snap follows the wrist into the broad pressure wave.
			var sweep := smoothstep(0, 0.235, t) * (1 - smoothstep(0.235, 0.97, t))
			var snap := smoothstep(0.16, 0.23, t) * (1 - smoothstep(0.23, 0.47, t))
			var slap := sin(TAU * (89 * t - 62 * t * t))
			data[i] = sweep * (air + 0.14 * (1 - t) * high) + snap * (0.38 * slap + 0.31 * high)
		else:
			var suction := smoothstep(0, 0.82, t) * (1 - smoothstep(0.79, 1, t))
			data[i] = suction * (0.84 + 3 * flutter) * (0.52 * air + 1.5 * (high - mid))
	return _wave(data, int(RATE * 0.23) if jet else 0)


## Irregular glottal pulses drive three resonances. The jaw opens quickly,
## hangs for a coarse bellow and closes into a low, broken growl.
static func _call(loud: bool) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 381 if loud else 170
	var data := PackedFloat32Array()
	data.resize(int(RATE * (2.26 if loud else 1.52)))
	var phase := 0.0
	var pitch := 40.0
	var voice := 0.6
	var crackle := 0.6
	var sub := 0.0
	var cry := 0.0
	var cry_speed := 0.0
	var low := 0.0
	var throat := 0.0
	var mouth := 0.0
	var rasp := 0.0
	var throat_speed := 0.0
	var mouth_speed := 0.0
	var rasp_speed := 0.0
	for i in data.size():
		var t := float(i) / data.size()
		var jaw := smoothstep(0.04, 0.25, t) * (1 - smoothstep(0.36, 0.94, t))
		if not loud:
			jaw *= 0.31
		phase += pitch / RATE
		sub += pitch * 0.54 / RATE
		if sub >= 1.0:
			sub -= 1.0
			crackle = rng.randf_range(0.4, 1.0)
		if phase >= 1.0:
			phase -= 1.0
			pitch = (28 + 71 * jaw + 8 * sin(24 * t) + 4 * sin(72 * t)) * rng.randf_range(0.62, 1.35)
			voice = rng.randf_range(0.5, 1.15)
		var wind := rng.randf_range(-1, 1)
		low = lerpf(low, wind, 0.075)
		var pulse := (1 - 7 * phase) * exp(-7 * phase) * voice
		var rattle := (1 - 14 * sub) * exp(-14 * sub) * crackle
		var breath := pulse + rattle + wind * (0.13 + 0.2 * jaw) + 0.45 * low
		throat_speed += (0.047 + 0.044 * jaw) * (breath - throat) - 0.023 * throat_speed
		throat += (0.047 + 0.044 * jaw) * throat_speed
		mouth_speed += (0.115 + 0.086 * jaw) * (breath - mouth) - 0.041 * mouth_speed
		mouth += (0.115 + 0.086 * jaw) * mouth_speed
		rasp_speed += (0.33 + 0.09 * jaw) * (wind - rasp) - 0.098 * rasp_speed
		rasp += (0.33 + 0.09 * jaw) * rasp_speed
		var howl := smoothstep(0.14, 0.23, t) * (1 - smoothstep(0.30, 0.63, t)) if loud else 0.0
		var resonance := 0.23 + howl * 0.11 + sin(73 * t) * 0.007
		cry_speed += resonance * (breath - cry) - 0.018 * cry_speed
		cry += resonance * cry_speed
		var tone := 0.94 * throat + 0.47 * mouth + (0.07 + 0.13 * jaw) * rasp + 0.55 * howl * cry
		var shape := smoothstep(0, 0.14, t) * (1 - smoothstep(0.64, 1, t))
		if not loud:
			# A brief catch in the throat precedes a deeper second rumble.
			shape *= 0.82 - 0.58 * smoothstep(0.16, 0.24, t) + 0.76 * smoothstep(0.26, 0.46, t)
		var flutter := (1.0 - sub) * (0.54 + 0.46 * crackle)
		data[i] = shape * (tone + 0.25 * wind * mouth + low) * (0.49 + 1.12 * flutter)
	return _wave(data)
