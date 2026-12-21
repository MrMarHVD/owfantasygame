extends RefCounted
## Ground profiles for the illustrated world. R cold exposure, G cinders,
## B local dampness (half is neutral), A wisteria. The signed moisture bias
## also affects the species, colour and height of the grass clumps.
const NEUTRAL := Color(0, 0, .5, 0)
const PROFILES := {
	&"alpine": Color(.50, 0, .54, 0),
	&"highlands": Color(.75, 0, .36, 0),
	&"frostfall": Color(1, 0, .5, 0),
	&"volcano": Color(0, 1, .18, 0),
	&"strand": Color(0, .65, .32, 0),
	&"heath": Color(0, 0, .22, 0),
	&"dead": Color(0, 0, .02, 0),
	&"tarn": Color(0, 0, 1, 0),
	&"magic": Color(0, 0, .8, 1),
	&"elderwood": Color(0, 0, .84, 0),
	&"spruce": Color(0, 0, .68, 0),
	&"deciduousEast": Color(0, 0, .57, 0),
	&"south": Color(0, 0, .6, 0),
	&"meadows": Color(0, 0, .41, 0),
	&"islet1": Color(0, 0, .66, 0),
	&"islet2": Color(0, 0, .57, 0),
	&"islet3": Color(0, 0, .32, 0),
	&"islet4": Color(0, 0, .68, 0),
	&"islet5": Color(0, 0, .59, 0),
}


## Filter the physical properties, never the region numbers. The resulting
## 16 m transition is shared by every LOD, even along coarse tile edges.
static func mask(regions: RefCounted) -> ImageTexture:
	var palette := PackedInt32Array([NEUTRAL.to_abgr32()])
	for key: StringName in regions._keys:
		var profile: Color = PROFILES.get(key, NEUTRAL)
		palette.append(profile.to_abgr32())
	var labels: PackedByteArray = regions._regions
	var packed := PackedInt32Array()
	packed.resize(labels.size())
	for i in labels.size():
		packed[i] = palette[labels[i]]
	var size: int = regions.WIDTH
	var image := Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, packed.to_byte_array())
	image.resize(size / 2, size / 2, Image.INTERPOLATE_BILINEAR)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func grass(cover: Color, region: StringName, elevation: float) -> Color:
	var profile: Color = PROFILES.get(region, NEUTRAL)
	cover.r = clampf(cover.r + .78 * (profile.b - .5), 0, 1)
	if profile.g > 0 or region == &"frostfall":
		cover.a = 0.0
	elif region == &"alpine":
		cover.a *= 1.0 - smoothstep(126, 164, elevation)
	elif region == &"highlands":
		cover.a *= .46 * (1.0 - smoothstep(118, 174, elevation))
	elif region == &"dead":
		cover.a *= .08
	elif region == &"heath" or region == &"islet3":
		cover.a *= .52
	elif region == &"tarn":
		cover.a *= .65
	return cover
