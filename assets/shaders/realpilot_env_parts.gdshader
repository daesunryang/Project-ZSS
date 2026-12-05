shader_type spatial;
render_mode cull_back;
// The merged details of the buildings of one cell of the Busan map (BusanKit):
// the opaque surface with per-building switches. See realpilot_env.gdshaderinc.
#define RP_PARTS
#define RP_CUT
#define RP_GLASS
#include "realpilot_env.gdshaderinc"
