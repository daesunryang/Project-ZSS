shader_type spatial;
render_mode cull_disabled;
// The merged details of the buildings of the cells the building the local
// player stands in touches (BusanTerrainVisuals.set_cut_area, docs/11
// §2.22): realpilot_env_parts.gdshader with the dark top where the cutaway
// cuts a piece (RP_CAP). See realpilot_env.gdshaderinc.
#define RP_PARTS
#define RP_CUT
#define RP_GLASS
#define RP_CAP
#include "realpilot_env.gdshaderinc"
