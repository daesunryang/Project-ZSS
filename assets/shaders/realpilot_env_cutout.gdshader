shader_type spatial;
render_mode cull_disabled;
// Two-sided alpha-scissor surface (leaf cards, chain link).
#define RP_CUTOUT
#include "realpilot_env.gdshaderinc"
