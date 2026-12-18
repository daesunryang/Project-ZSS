shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Reference positions in UV2 keep the cheek detail attached to the moving face.
uniform sampler2D cloth : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D surface_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(1.);
uniform float intensity = 0.0;
uniform float skin_gain = 1.0;
uniform float age = 0.0;
uniform float freckles = 0.0;
uniform vec2 anchor = vec2(-.004,1.64);
uniform bool face = false;
uniform bool hair = false;
uniform bool jacket = false;
uniform bool neutral_cuff = false;
uniform bool woman = false;
uniform bool neck = false;
uniform bool liner = false;
uniform bool textile = false;
uniform bool pullover = false;
uniform bool use_map = true;
uniform bool use_normal = true;
uniform bool locks = false;
uniform bool nape = false;
uniform bool join_crown = false;
uniform bool yoke = false;

// Rest-pose landmarks are in metres. A zero surface leaves all preview
// materials untouched. Surface 1 is skin and 2 is cloth, leather or rubber.
uniform int wear_surface = 0;
uniform float soil = 0.0;
// -2 closed cut, -1 bruise, 0 clean, (0,1] drying blood, 2 active bleed.
uniform vec4 marks_upper = vec4(0.0); // head, torso, left and right arm
uniform vec4 marks_limbs = vec4(0.0); // hands, legs (left first)
uniform vec2 marks_feet = vec2(0.0);

// Detailed survivors keep the same geometry and hair when they turn.
// 0 = living, 1..3 = ModularZombieLook patterns a..c.
uniform int turned_pattern = 0;
uniform bool turned_eyes = false;
uniform bool turned_scalp = false;
uniform bool turned_runner = false;

float seed(vec2 xy) {
	return fract(sin(dot(xy,vec2(127.1,311.7)))*43758.545);
}

float spot(vec2 p) {
	vec2 id = floor(p);
	vec2 point = vec2(seed(id),seed(id+vec2(31.5,2.8)));
	float radius = .07 + .18 * seed(id+2.);
	return (1.-smoothstep(radius*.4,radius,length(fract(p)-point*.68-.16))) * step(.41,seed(id-3.));
}

float wear_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 t = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(seed(i),seed(i+vec2(1.,0.)),t.x),
			mix(seed(i+vec2(0.,1.)),seed(i+vec2(1.)),t.x),t.y);
}

// Keep the marks on anatomy, even when the arm hangs at the character's side.
// Positive X is the character's left in the bind pose.
vec3 weathered(vec3 base, vec2 xy, float depth, inout float rough) {
	bool skin = wear_surface == 1;
	bool left = xy.x > 0.;
	float ax = abs(xy.x);
	bool head = face;
	bool arm = ax > .235 && xy.y > 1.29;
	bool hand = arm && ax > .692;
	bool foot = xy.y < .116;
	bool leg = xy.y < .88 && !foot;
	vec2 p = xy;
	float mark = marks_upper.y;
	if (head) {
		mark = marks_upper.x;
		p = (xy-anchor-vec2(.043,-.029))/vec2(.030,.022);
	} else if (hand) {
		mark = left ? marks_limbs.x : marks_limbs.y;
		p = vec2(xy.y-(woman && !left ? 1.454 : 1.472),.752-ax)/vec2(.032,.047);
	} else if (arm) {
		mark = left ? marks_upper.z : marks_upper.w;
		p = vec2(xy.y-1.47,(left ? .451 : .505)-ax)/vec2(.048,.089);
	} else if (foot) {
		mark = left ? marks_feet.x : marks_feet.y;
		p = vec2(ax-.114,xy.y-.077)/vec2(.051,.039);
	} else if (leg) {
		mark = left ? marks_limbs.z : marks_limbs.w;
		p = vec2(ax-.102,xy.y-(left ? .432 : .385))/vec2(.064,.115);
	} else {
		p = (xy-vec2(-.079,1.248))/vec2(.091,.116);
	}
	if (soil > 0.) {
		// A broken dusty tide line above the soles, rubbed knees and sleeve ends.
		float level = 1.-smoothstep(.065,.42,xy.y);
		float knee = 1.-smoothstep(.018,.106,abs(xy.y-.50));
		float cuff = arm ? smoothstep(.33,.72,ax) : 0.;
		float contact = head ? .19 : max(level,max(.6*knee,.62*cuff));
		vec2 q = xy * (head ? 48. : 13.);
		float patchy = wear_noise(q)*.53+wear_noise(q*3.6)*.29+wear_noise(q*11.4)*.18;
		float fleck = spot(xy*68.);
		float dust = smoothstep(.44,.84,patchy+.23*contact+.14*fleck);
		float density = soil*(head ? .27 : .34+.44*contact);
		vec3 earth = mix(vec3(.061,.034,.017),vec3(.268,.178,.098),patchy);
		base = mix(base,earth*(.55+base),density*(.11+.89*dust));
		rough = mix(rough,.94,density*dust);
	}
	// Fade over the side of each limb in the bind pose. The surface facing
	// the camera changes when the actor turns, but the wound must stay put.
	float midplane = head ? .043 : (arm ? (woman ? -.077 : -.066) : (leg ? -.028 : 0.));
	float front = smoothstep(midplane-.008,midplane+.016,depth);
	if (front == 0. || mark == 0. || (mark < 0. && !skin) || max(abs(p.x),abs(p.y)) > 1.64) {
		return base;
	}
	vec2 offset = vec2(head ? 1. : (arm ? 4. : 7.), leg ? 9. : (arm && left ? 2. : 3.));
	float grain = wear_noise(p*5.6+offset)*.62+wear_noise(p*21.+offset)*.38;
	float r = length(p)+.45*(grain-.5);
	float bruise = front*(1.-smoothstep(.20,1.08,r))*(.38+.62*grain);
	if (mark == -1.) {
		return mix(base,base*vec3(.55,.28,.45),bruise*.69);
	}
	// Taper the cut and break up the edge of the stain, with a thin run below.
	float slope = head ? .42 : (arm ? -.34 : (leg ? .71 : .12));
	float slit = abs(p.y-slope*p.x-.089*(grain-.5));
	float aa = min(.22,fwidth(slit));
	float cut = (1.-smoothstep(.018,.065+aa,slit))*(1.-smoothstep(.31,.67,abs(p.x)));
	if (skin) {
		base *= 1.-vec3(.08,.43,.38)*bruise;
		base = mix(base,vec3(.128,.024,.016),front*.68*cut);
	}
	if (mark < 0.) { return base; }
	float wet = step(1.5,mark);
	float bleed = min(1.,mark);
	float pool = 1.-smoothstep(skin ? .04 : .21,skin ? .49 : .84,r+(skin ? 0. : .37*(grain-.5)));
	float drips = spot(p*4.8+offset)*(1.-smoothstep(.6,1.44,r));
	float line = abs(p.x+.19+.043*sin(7.*p.y)+.041*(grain-.5));
	float run = (1.-smoothstep(.01,.054+aa,line))*smoothstep(.04,.32,-p.y)
			*(1.-smoothstep(.87,1.13,-p.y));
	float stain = max(max(pool*(.55+.45*grain),.82*drips),max(cut,run*.89));
	if (!skin) {
		float soak = 1.-smoothstep(.025,.28,slit+.21*abs(p.x)+.18*(grain-.5));
		stain = max(max(.95*pool,soak),max(.59*drips,run*.31));
	}
	vec3 pigment = mix(vec3(.060,.011,.005),vec3(.243,.006,.003),wet);
	stain *= front;
	rough = mix(rough,.33,stain*wet);
	return mix(base,pigment*(.44+.61*grain+.59*base),bleed*stain);
}

// The fitted corneas use the same local UV range for each eye.
vec3 clouded_eye(vec3 original, vec2 uv) {
	vec2 d = (uv-vec2(.5,.445))*vec2(3.125,1.);
	float radius = length(d);
	float iris = 1.-smoothstep(.55,.73,radius);
	float edge = smoothstep(.39,.60,radius);
	float pupil = 1.-smoothstep(.16,.28,radius);
	float shade = smoothstep(.04,.44,uv.y)*(1.-smoothstep(.78,1.,uv.y));
	float fibre = wear_noise(normalize(d+vec2(.0001))*11.);
	vec3 haze = vec3(.28,.34,.30)*(.92+.19*fibre-.44*edge-.55*pupil);
	return mix(original*vec3(.88,1.,.96),haze,iris*(.27+.61*shade));
}

// A bounded hash keeps the samples at adjacent cell boundaries identical.
float skin_hash(vec2 cell) {
	vec3 p = fract(cell.xyx*vec3(.1031,.1030,.0973));
	p += dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}

float skin_noise(vec2 q) {
	vec2 i = floor(q);
	vec2 u = smoothstep(vec2(0.),vec2(1.),fract(q));
	return mix(mix(skin_hash(i),skin_hash(i+vec2(1.,0.)),u.x),
		mix(skin_hash(i+vec2(0.,1.)),skin_hash(i+vec2(1.)),u.x),u.y);
}

float mottling(vec2 q) {
	vec2 w = q + .29*sin(q.yx*1.8);
	mat2 turn = mat2(vec2(.8,.6),vec2(-.6,.8));
	return .49*skin_noise(w)+.29*skin_noise(turn*w*3.72)+.22*skin_noise(w*13.3);
}

vec3 turned_tone(vec3 pigment) {
	float light = dot(pigment,vec3(.213,.715,.072));
	return mix(vec3(light)*vec3(.87,1.02,.97),pigment,.28);
}

// Work in the unposed model's coordinates. Keep complexion, freckles,
// clothing dyes and features visible beneath the mottling and stains.
vec3 turned_surface(vec3 base, vec2 xy, float z, float collar_skin) {
	float variant = float(turned_pattern);
	float side = turned_pattern == 2 ? -1. : 1.;
	vec2 seed_offset = vec2(5.3,11.7)*variant;
	float skin = wear_surface == 1 ? 1. : (jacket ? collar_skin : 0.);
	vec2 q = xy*(face ? 60. : 17.) + z*vec2(7.,3.) + seed_offset;
	float cloudy = mottling(q);
	float patch = smoothstep(.26,.81,cloudy);
	float light = dot(base,vec3(.213,.715,.072));
	vec3 pallor = turned_tone(base);
	pallor *= mix(vec3(.78,.78,.79),vec3(1.02,1.04,1.),patch);
	base = mix(base,pallor,skin);
	float bleed = 0.;
	if (face) {
		vec2 p = xy-anchor;
		float front = smoothstep(.026,.063,z);
		vec2 eye = vec2(abs(p.x)-.033,p.y+.004);
		float socket = 1.-smoothstep(.21,1.22,length(eye/vec2(.027,.017))+.18*(cloudy-.5));
		float hollow = 1.-smoothstep(.20,1.,length((eye-vec2(.019,-.037))/vec2(.023,.025)));
		base *= 1.-front*(vec3(.53,.64,.54)*socket+vec3(.24,.28,.21)*hollow);
		// Uneven dried traces at one corner of the mouth and on the chin.
		vec2 lip = vec2(p.x*side,p.y+(woman ? .076 : .064));
		float corner = turned_pattern == 3 ? .011 : .021;
		float smear = length((lip-vec2(corner,-.006))/vec2(.019,.014));
		float drip = abs(lip.x-corner+lip.y*.18-.005*(cloudy-.5)+.001*sin(lip.y*390.));
		float trail = (1.-smoothstep(.0006,.003,drip))*smoothstep(-.046,-.021,lip.y)*(1.-smoothstep(-.005,.002,lip.y));
		float spray = spot(xy*165.+seed_offset)*(1.-smoothstep(.7,2.2,smear));
		bleed = front*max(.72*spray,max(.88*trail,1.-smoothstep(.25,1.3,smear+.96*(cloudy-.5))));
	} else {
		// On the collar, cuffs and trouser leg only. The reference depth
		// prevents a stain from projecting through the back of the garment.
		vec2 chest = vec2(side*xy.x,xy.y);
		vec2 centre = turned_pattern == 3 ? vec2(-.105,1.345) : vec2(.049,1.414);
		float bib = length((chest-centre)/vec2(.095,.112));
		float wrist = 1.-smoothstep(.12,.36,abs(xy.x-.80*side)+abs(xy.y-1.46)*2.);
		float knee = length((chest-vec2(-.107,.539))/vec2(.078,.158));
		float footprint = max(1.-smoothstep(.3,1.65,min(bib,knee)),wrist*.82);
		float wet = smoothstep(.33,.74,cloudy)*footprint;
		float specks = spot(xy*98.+seed_offset+.13*cloudy)*smoothstep(.02,.56,footprint);
		bleed = smoothstep(abs(xy.x)>.35 ? -.086 : -.008,abs(xy.x)>.35 ? -.045 : .045,z)
				*max(wet,specks*.74);
	}
	vec3 dry = vec3(.105,.009,.006)*(.47+.80*cloudy+.44*light);
	return mix(base,dry,bleed*.93);
}

void fragment(){
	vec4 tex = texture(cloth,UV);
	vec3 col = COLOR.rgb;
	if (use_map && !locks) { col *= tex.rgb; }
	vec3 scanned = col;
	float lum = dot(col,vec3(.25,.63,.12));
	vec3 dye = tint * (.18+lum*3.1);
	if (hair) { dye = tint * (.35+lum*5.); }
	float region = intensity;
	float detail_depth = textile ? 1.15 : .75;
	float skin_region = 1.;
	if (jacket) {
		vec2 pos = UV2*.10+vec2(0.,1.60);
		float neck_area = smoothstep(1.425,1.48,pos.y)*(1.-smoothstep(.065,.108,abs(pos.x)));
		float flesh = smoothstep(1.18,1.53,col.g/max(.001,col.b))*smoothstep(.035,.11,col.g);
		skin_region = neck_area*flesh;
		// Retain the contrast of the light T-shirt, zipper, piping and buttons.
		float chroma = max(max(col.r,col.g),col.b)-min(min(col.r,col.g),col.b);
		region *= smoothstep(.01,.06,chroma)*(1.-smoothstep(.32,.61,lum))*(1.-skin_region);
	}
	if (neutral_cuff) {
		float x = abs(UV2.x)*.1;
		float join = smoothstep(.557,.619,x)*(1.-smoothstep(.714,.752,x));
		detail_depth *= 1.-join;
		vec3 skin = woman ? vec3(.472,.231,.165) : vec3(.448,.205,.117);
		col = mix(col,skin*(.93+.07*seed(floor(UV*1024.))),join);
	}
	if (neck) {
		float y = UV2.y*.10+1.60;
		vec3 tone = woman ? vec3(.428,.211,.132) : vec3(.385,.177,.098);
		float edge = 1.-smoothstep(1.559,1.593,y);
		if (!liner) {
			float side = smoothstep(.028,.046,abs(UV2.x)*.10);
			float remnant = smoothstep(2.5,3.5,col.r/max(.001,col.g));
			float blend = edge*max(mix(.65,1.,side),remnant);
			col = mix(col,tone*.66,blend);
			detail_depth *= 1.-blend;
		}
	}
	col = mix(col,dye,region);
	float join_weight = 0.;
	if (nape || join_crown) {
		// Use the same rest-space coordinates on both sides of the cut.
		vec2 xy = nape ? UV : UV2*.1+vec2(0.,1.6);
		float v = (1.665-xy.y)*8.;
		float x = xy.x-.005;
		float arc = smoothstep(-.23,.75,v);
		float u = x*(14.+18.*arc)+.10*sin(5.1*v+x*24.);
		float sweep = u*6.4+.28*sin(4.*u+4.*v)+.14*cos(5.*u-7.*v);
		float width = fwidth(sweep);
		float wave = .115*cos(sweep*2.9+.54*sin(sweep));
		wave += .15*sin(sweep*8.4+sin(sweep*3.))*(1.-smoothstep(.10,.47,width));
		float sheen = .093*cos(v*7.+sin(2.3*u))+.085*cos(sweep);
		float edge = xy.y+.004*sin(7.*u)+.008*abs(x)*10.;
		join_weight = nape ? 1. : 1.-smoothstep(1.649,1.702,edge);
		float roots = smoothstep(1.58,1.621,xy.y);
		vec3 base = mix(vec3(.029,.017,.012),tint*.465,intensity);
		vec3 strands = base*(1.+sheen+wave*(1.-smoothstep(.31,1.1,width)));
		col = mix(col,strands,join_weight*mix(.61,.97,roots));
	}
	if (locks && !nape) {
		// Interpolate along a lock, not across the screen. Retain the wider
		// bands at a distance, suppress individual fibres below pixel size.
		float v = (UV.y-.046)/.144;
		float u = (UV.x-.382)/.030;
		float coord = u*7.7 + .23*sin(u*4.+v*6.) + .11*cos(7.*u-8.*v);
		float coarse = cos(coord*3.8+.7*sin(coord*1.9));
		float fibre = cos(coord*11.3+sin(coord*4.1)+v*3.);
		float shine = cos(6.*v+sin(4.*u)*.54);
		float width = fwidth(coord);
		float contrast = 1.+.23*coarse*(1.-smoothstep(.22,.85,width));
		contrast += .25*fibre*(1.-smoothstep(.08,.31,width))+.062*shine;
		float thin = smoothstep(.72,.96,v)*(1.-smoothstep(.22,.84,width));
		if (coarse*.53+fibre*.47 > 1.-.62*thin) { discard; }
		col *= contrast;
	}
	if (yoke) {
		// Stable reference coordinates in metres, including the stitch returns.
		vec2 p = UV*mat2(vec2(.94,.34),vec2(-.34,.94));
		vec2 thread = p*vec2(1510.,1280.);
		vec2 cell = p*230.;
		vec2 f = smoothstep(vec2(0.),vec2(1.),fract(cell));
		vec2 c = floor(cell);
		float nap = mix(mix(seed(c),seed(c+vec2(1.,0.)),f.x),
			mix(seed(c+vec2(0.,1.)),seed(c+vec2(1.)),f.x),f.y);
		float twill = sin(thread.x+.75*cos(thread.y))*cos(thread.y);
		float wear = .105*(nap-.5)+.047*sin(p.x*169.+sin(p.y*246.));
		col *= 1.+wear+.067*twill*(1.-smoothstep(1.,4.,length(fwidth(thread))));
		col += vec3(.003,.0015,.001)*smoothstep(.56,.99,nap);
	}
	if (textile) {
		vec2 xy = UV2*.10+vec2(0.,1.60);
		vec2 knit = xy*vec2(2100.,1660.);
		float aa = 1.-smoothstep(2.,6.,length(fwidth(knit)));
		float yarn = sin(knit.x+1.32*sin(knit.y))*cos(knit.y);
		float lint = seed(floor(xy*550.));
		float fade = .96+.028*sin(xy.x*79.+xy.y*14.)*sin(xy.y*130.);
		col *= (fade+.08*aa*yarn+.096*(lint-.5));
		if (pullover) {
			// Twin raglan seams and a broken line of topstitching.
			float line = abs(xy.x) - (.088 + .52*(1.49-xy.y));
			float band = smoothstep(1.317,1.374,xy.y)*(1.-smoothstep(1.496,1.53,xy.y));
			float seam = max(.0009,fwidth(line)*.60);
			float thread = .64+.36*cos(xy.y*908.);
			float groove = 1.-smoothstep(.0008,.0017+seam,abs(line));
			float edge = 1.-smoothstep(.0003,.0007+seam,abs(abs(line)-.004));
			col *= 1.+band*(.25*edge*thread-.35*groove);
		}
	}
	if (face) {
		vec2 p = UV2*.10+vec2(0.,1.60)-anchor;
		p.x = abs(p.x);
		float cheek = 1.-smoothstep(.5,1.,length((p-vec2(.041,-.023))/vec2(.034,.021)));
		float bridge = 1.-smoothstep(.4,1.,length((p-vec2(0.,-.016))/vec2(.023,.013)));
		float dots = spot(UV2*21.)*.76 + spot(UV2*33.)*.38;
		col *= 1.-vec3(.42,.67,.80)*freckles*max(cheek,bridge)*min(1.,dots);
		float under = 1.-smoothstep(.1,1.,length((p-vec2(.034,-.011))/vec2(.021,.010)));
		float smile = exp(-pow(abs(p.x-.012+p.y*.32)*350.,2.)) * smoothstep(.02,.028,-p.y)*(1.-smoothstep(.058,.076,-p.y));
		float forehead = smoothstep(.022,.035,p.y)*(1.-smoothstep(.051,.065,p.y))*(1.-smoothstep(.037,.065,p.x));
		float wrinkle = pow(.5+.5*sin(p.y*792.+sin(p.x*110.)),9.)*forehead;
		col = mix(col, vec3(lum), age*.17);
		col *= 1.-age*(under*.27+smile*.16+wrinkle*.25);
	}
	ALBEDO = turned_scalp && turned_pattern > 0 ? col : col*mix(1.,skin_gain,skin_region);
	ROUGHNESS = .66;
	if (locks) { ROUGHNESS = .66; SPECULAR = .375; }
	if (nape || join_crown) { SPECULAR = mix(.5,.26,join_weight); }
	if (yoke) { ROUGHNESS = .66; SPECULAR = .46; }
	if (textile) { ROUGHNESS = .84; SPECULAR = .21; }
	if (turned_pattern > 0) {
		if (turned_eyes) {
			ALBEDO = clouded_eye(ALBEDO,UV);
			ROUGHNESS = .36;
		} else if (turned_scalp) {
			// A narrow band of the original forehead shares the scanned hair
			// mesh. Identify it from the source, even under a custom dye.
			float edge_skin = smoothstep(.021,.092,scanned.g)*smoothstep(.022,.085,scanned.r-scanned.b);
			ALBEDO = mix(ALBEDO,turned_tone(scanned)*.90*skin_gain,edge_skin);
		} else if (wear_surface != 0) {
			float collar = skin_region;
			if (jacket) {
				float warm = smoothstep(.016,.058,scanned.r-scanned.b)*smoothstep(.03,.105,scanned.g);
				collar = max(collar,warm*smoothstep(1.38,1.45,UV2.y*.1+1.6));
			}
			ALBEDO = turned_surface(ALBEDO,UV2*.1+vec2(0.,1.6),(COLOR.a-.5)*.5,collar);
		}
	}
	if (wear_surface != 0) {
		float rough = ROUGHNESS;
		ALBEDO = weathered(ALBEDO, UV2*.1+vec2(0.,1.6), (COLOR.a-.5)*.5, rough);
		ROUGHNESS = rough;
	}
	if (turned_pattern > 0 && turned_runner) {
		ALBEDO *= vec3(1.,.66,.62);
	}
	if (use_normal && !locks) {
		NORMAL_MAP = texture(surface_normal,UV).rgb;
		NORMAL_MAP_DEPTH = detail_depth*(1.-.82*join_weight);
	}
}

