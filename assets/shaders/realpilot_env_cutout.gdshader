shader_type spatial;
render_mode cull_disabled;
// Two-sided alpha-scissor surface (leaf cards, chain link).
#define RP_CUTOUT
#define RP_DISCARDS
#include "realpilot_env.gdshaderinc"
