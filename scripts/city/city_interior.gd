class_name CityInterior
extends RefCounted
## The staircase and the front hall are fixed circulation space. Mirror the
## entire plan with the door so furniture never crosses the route upstairs.

const Panelling := preload("res://scripts/city/city_panelling.gd")
const RISE := 3.35
const FLOOR := 0.04


static func floor_frame(lot: Dictionary, level: int) -> Transform3D:
	var frame: Transform3D = lot.frame
	if lot.style % 2 != 0:
		frame.basis.x *= -1
	return frame.translated_local(Vector3.UP * (FLOOR + level * RISE))


static func build(lot: Dictionary) -> CityMesh:
	var m := CityMesh.new()
	m.frame = floor_frame(lot, 0)
	CityStair.build(m, lot)
	var studio := CityStudio.for_house(lot)
	for level in lot.floors:
		m.frame = floor_frame(lot, level)
		CityDecor.build(m, lot, level)
		if level == 0:
			CityKitchen.build(m, lot, level)
			CityDining.build(m, lot, level)
			Panelling.build(m, lot, studio.trade)
		else:
			_partition(m, lot.width)
			if level == 1:
				CityBedroom.build(m, lot, level)
			else:
				studio.build(m, lot)
	if lot.style % 2 != 0:
		m.reverse_winding()
	return m


static func _partition(m: CityMesh, width: float) -> void:
	var left := -width * 0.5 + 0.25
	var stair := width * 0.5 - 2.75
	var jamb := left + 1.18
	var gap := 1.3
	for span: Vector2 in [Vector2(left, jamb), Vector2(jamb + gap, stair)]:
		var center := Vector3((span.x + span.y) * 0.5, 1.585, -2.04)
		var size := Vector3(span.y - span.x, 3.17, 0.12)
		m.box(center, size, &"plaster")
		m.collider(center, size)
		m.box(Vector3(center.x, 0.09, center.z), Vector3(size.x, 0.18, 0.15), &"walnut")
	for x: float in [jamb, jamb + gap]:
		m.box(Vector3(x, 1.14, -2.04), Vector3(0.11, 2.28, 0.19), &"oak")
		m.box(Vector3(x, 2.22, -2.04), Vector3(0.17, 0.1, 0.24), &"walnut")
	var lintel := Vector3(jamb + gap * 0.5, 2.71, -2.04)
	m.box(lintel, Vector3(gap, 0.92, 0.12), &"plaster")
	m.collider(lintel, Vector3(gap, 0.92, 0.12))
	m.box(Vector3(lintel.x, 2.34, -2.04), Vector3(gap + 0.32, 0.16, 0.20), &"oak")


static func light_points(lot: Dictionary) -> PackedVector3Array:
	var points := PackedVector3Array()
	for level in lot.floors:
		points.append(floor_frame(lot, level) * (CityDecor.light_position(lot, level) - Vector3.UP * 0.26))
	return points


static func light_rooms(parent: Node3D, lot: Dictionary) -> void:
	for point in light_points(lot):
		var lamp := OmniLight3D.new()
		lamp.position = point
		lamp.light_color = Color("ffdcab")
		lamp.light_energy = 3.0
		lamp.omni_range = 5.4
		lamp.distance_fade_enabled = true
		# Nearby beams and walls occlude the lamp. Fade it outside the house.
		lamp.shadow_enabled = true
		lamp.distance_fade_begin = 5.5
		lamp.distance_fade_shadow = 5.5
		lamp.distance_fade_length = 1.5
		parent.add_child(lamp)
