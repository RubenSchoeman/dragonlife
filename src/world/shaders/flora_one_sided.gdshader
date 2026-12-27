// Plants (FloraLayer): vertex colours as albedo (sRGB), lit as usual,
// darkened in cloud shadows. Same look as the StandardMaterial3D it replaced.
shader_type spatial;
render_mode cull_back;

#include "res://src/world/shaders/flora.gdshaderinc"
