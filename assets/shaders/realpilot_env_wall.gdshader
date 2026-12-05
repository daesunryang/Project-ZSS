shader_type spatial;
render_mode cull_disabled;
// A wall piece of the building grid (StructureVisuals, docs/11 §2.22) while
// what the local player sees is on: the opaque surface, cut away with the
// cutaway, a window opened in it where INSTANCE_CUSTOM.r is 1. Two-sided only
// where the inside of the piece is seen (the shader leaves the rest
// one-sided). See realpilot_env.gdshaderinc.
#define RP_WALL
#define RP_CUT
#include "realpilot_env.gdshaderinc"
