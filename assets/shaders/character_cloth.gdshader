shader_type spatial;
// Single-surface cloth, leather and hair shells: both faces are rendered (Godot flips
// the normal on back faces), so hems and the inside of sleeves look solid.
render_mode cull_disabled;

#include "res://assets/shaders/character.gdshaderinc"
