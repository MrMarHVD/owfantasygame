extends RefCounted
## Original chart engravings in sheet order. The same glyph identifies a
## site on the compass, the full chart and its key.
const SHEET := preload("res://assets/textures/map/landmarks.png")
const SURVEY := preload("res://assets/textures/map/survey.svg")
const SIZE := 128
const KINDS := [&"ruin", &"cave", &"den", &"town", &"shrine", &"tower", &"gate", &"fountain",
	&"madaf", &"gumuoros", &"amenge", &"dugilarans", &"synunros",
	&"giant", &"wisteria", &"timber", &"boulder", &"pool", &"fungi", &"flower",
	&"glacier", &"ice_cave", &"peak", &"braid", &"arch", &"spires", &"rapids", &"pine", &"caldera",
	&"broadleaf", &"spruce", &"ferry", &"waypost"]
const TITLES := ["Ruin", "Cave", "Oreic Den", "Town", "Shrine", "Tower", "Gate", "Fountain",
	"Madaf", "Gumuoros", "Amenge", "Dugilarans", "Synunros",
	"Giant tree", "Wisteria", "Fallen log", "Boulder", "Pool", "Fungi", "Flowers",
	"Glacier", "Ice cave", "Peak", "Meltwater", "Arch", "Spires", "Rapids", "Pine", "Caldera",
	"Broadleaf", "Spruce", "Ferry", "Waypost"]


static func title(kind: StringName) -> String:
	var index := KINDS.find(kind)
	return TITLES[index] if index >= 0 else "Landmark"


static func draw(control: Control, kind: StringName, pos: Vector2, diameter: float) -> void:
	var index := KINDS.find(kind)
	if index < 0:
		control.draw_circle(pos, diameter * .21, Color("251f17"))
		control.draw_circle(pos, diameter * .15, Color("fff2bf"))
		return
	var sheet := SHEET
	var first_survey := KINDS.find(&"madaf")
	if index >= first_survey:
		sheet = SURVEY
		index -= first_survey
	var source := Rect2(index * SIZE, 0, SIZE, SIZE)
	var area := Rect2(pos - Vector2.ONE * diameter * .5, Vector2.ONE * diameter)
	var shadow := area.grow(1)
	shadow.position.y += 1.5
	control.draw_texture_rect_region(sheet, shadow, source, Color("130f08ce"))
	control.draw_texture_rect_region(sheet, area, source)
