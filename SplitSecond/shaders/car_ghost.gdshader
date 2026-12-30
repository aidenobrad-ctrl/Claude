// The see-through car: the player for a few seconds after a restart, and wrecks as they clear.
shader_type spatial;
render_mode cull_back;

#define GHOST
#include "night.gdshaderinc"
#include "car.gdshaderinc"
