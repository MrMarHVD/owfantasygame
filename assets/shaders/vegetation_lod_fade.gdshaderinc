// Per-plant dithered LOD cross-fade for trees and bushes.
//
// Godot's built-in visibility-range fade alpha-blends the whole MultiMesh,
// which moves every tree of a chunk into the transparent pass (no depth
// pre-pass, no per-triangle sorting): far branches and leaves then show
// through the canopy. Instead each plant instance dissolves with an ordered
// screen-space dither that stays opaque and depth-correct. The near and far
// LOD use complementary thresholds on the same noise, so every pixel is drawn
// by exactly one LOD during the transition.
//
// `lod_fade_range` (per MultiMeshInstance3D, distances in metres from the
// player camera to the plant's origin):
//   x..y  fade-in band  (visible beyond y)
//   z..w  fade-out band (hidden beyond w)
// The default keeps the plant always visible (dev scenes, tools).

instance uniform vec4 lod_fade_range = vec4(-2.0, -1.0, 1.0e9, 2.0e9);

varying float lod_fade_in;
varying float lod_fade_out;

// Fade-in / fade-out amounts for a plant; call in vertex() and store in
// `lod_fade_in` / `lod_fade_out` (varyings can only be written there). Uses
// MAIN_CAM_INV_VIEW_MATRIX in all passes so culling, colour and shadows
// agree even when the camera moves after the world's process callback.
vec2 lod_fade_amounts(mat4 model_matrix, vec3 camera_position) {
	float distance_to_camera = distance(model_matrix[3].xyz, camera_position);
	return vec2(
		smoothstep(lod_fade_range.x, lod_fade_range.y, distance_to_camera),
		smoothstep(lod_fade_range.z, lod_fade_range.w, distance_to_camera));
}

// Interleaved gradient noise (Jimenez 2014): a well-distributed per-pixel
// threshold in [0, 1) that TAA resolves into a smooth dissolve.
float lod_dither_noise(vec2 frag_coord) {
	return fract(52.9829189 * fract(dot(frag_coord, vec2(0.06711056, 0.00583715))));
}

// Call first in fragment(). A pixel is kept while noise < fade-in and
// noise >= fade-out, so a fading-out near LOD and a fading-in far LOD with
// the same band cover complementary pixels.
void lod_fade_fragment(vec2 frag_coord) {
	if (lod_fade_in >= 1.0 && lod_fade_out <= 0.0) {
		return;
	}
	float noise = lod_dither_noise(frag_coord);
	if (noise >= lod_fade_in || noise < lod_fade_out) {
		discard;
	}
}
