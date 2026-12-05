shader_type spatial;
render_mode cull_back;
// A wall piece of a building with a window in it (StructureVisuals,
// docs/11 §2.22): the opaque surface with an opening cut into it, a frame
// around it and a pane one looks through. See realpilot_env.gdshaderinc.
#define RP_OPENING
#define RP_DISCARDS
#include "realpilot_env.gdshaderinc"
