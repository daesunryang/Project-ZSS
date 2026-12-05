shader_type spatial;
render_mode cull_back;
// Doors and the cladding of the building the local player stands in (docs/11
// §2.22, set_cut_area): the opaque surface, cut away with the cutaway. Thin,
// so one-sided with no dark top (two-sided draws the back of every pixel
// too). See realpilot_env.gdshaderinc.
#define RP_CUT
#include "realpilot_env.gdshaderinc"
