shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// One atlas is shared by the port. Surface selection is constant for a
// whole face, so each pixel only needs one detailed material sample.
uniform sampler2D paint : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D wear : filter_linear_mipmap, repeat_enable;
uniform sampler2D lamps : filter_linear, repeat_disable;
uniform bool has_paint = false;
uniform int area = 0;
uniform float lightning = 0.;
varying vec2 planar;
varying vec2 panel;
varying vec3 position;
varying float strength;

void vertex() {
	position = VERTEX;
	vec3 axis = abs(NORMAL);
	vec2 at = axis.y > 0.59 ? VERTEX.xz : (axis.x > axis.z ? vec2(VERTEX.z,-VERTEX.y) : vec2(VERTEX.x,-VERTEX.y));
	// Street lamps and balconies get the steel panel. Masonry gets plaster.
	float warm = step(COLOR.g*1.32,COLOR.r);
	float painted_metal = max(warm,1.0-step(0.40,COLOR.r));
	strength = 0.63;
	panel = vec2(painted_metal,1.0);
	float span = 2.9;
	if (area==1) {
		panel = vec2(0.0,0.0);
		span = 5.8;
		strength = .72;
	} else if (area==2) {
		panel = vec2(1.0,0.0);
		span = 5.7;
		strength = .74;
	} else if (area==3) {
		panel = vec2(1.0);
		span = 2.7;
	} else if (area==4) {
		strength = .45;
	}
	planar = at / span;
}

void fragment() {
	vec2 q = position.xz+position.y*vec2(0.66,-0.72);
	float stain = texture(wear,q*0.041).r;
	float cloud = texture(wear,q*0.011+vec2(0.4,0.23)).r;
	vec3 base = COLOR.rgb;
	float value = 0.69 + 0.18 * stain + 0.4 * cloud;
	vec3 modulate = vec3(1.0);
	if (has_paint) {
		vec2 stagger = planar+vec2(.018,-.023)*stain;
		vec2 tile = abs(fract(stagger*.5)*2.0-1.0);
		vec2 atlas = panel*.5+mix(vec2(.012),vec2(.488),tile);
		vec3 pigment = texture(paint,atlas,0.65).rgb;
		float tone = dot(pigment,vec3(.25,.63,.12));
		vec3 grain = vec3(tone) + (pigment-tone)*.45;
		// Keep the painted midtones close to each material's authored tint.
		float center = (area==2) ? .32 : (area==1 ? .55 : .52-panel.x*.14);
		modulate = 1.0+clamp((grain-center)*1.36,vec3(-.7),vec3(.45))*strength;
	} else {
		modulate = vec3(.62+.78*texture(wear,planar*.79).r);
	}
	if (area==2 || area==1) {
		// Cool sky reflected in the lowest, dampest patches.
		float slick = 1.0-smoothstep(.10,.43,stain);
		base = mix(base,vec3(.25,.32,.36),slick*.28);
		float y = position.z;
		float x = position.x;
		float edge = min(abs(abs(x-16.5)-2.0),abs(abs(y-26.5)-2.0));
		value *= .64+.36*smoothstep(0.0,.6,edge);
		if(area==1) {
			base *= vec3(.88,.94,1.0);
			float wall = min(x+1.0,32.0-y);
			value *= 0.66+0.34*smoothstep(0.0,3.5,wall+stain);
			vec2 d = abs(position.xz-vec2(9.,9.5))-vec2(4.3,3.8);
			float contact = abs(max(d.x,d.y));
			value *= .69+.31*smoothstep(0.,1.,contact);
		}
		if(area==2 && COLOR.r>.49) {
			value *= .51+.54*smoothstep(.21,.6,stain);
		}
	} else if(area==3) {
		// Courses of overlapping clay, darkest beneath the skylight.
		float course = fract(position.y * 11.0+stain*.51);
		value *= .77+.23*smoothstep(0.,.22,course);
		value *= .68+.35*smoothstep(.12,.53,stain);
	} else if(area==4) {
		// Rust and salt blooms along the waterline.
		float waterline = 1.0-smoothstep(-.37,.11,position.y+stain*.38);
		base = mix(base,vec3(.21,.18,.16),waterline*.66);
		value *= .78+.29*smoothstep(.12,.51,stain);
	}
	vec3 wash = base * modulate * value;
	if (area<=2) {
		vec2 location = (position.xz+4.0)* (6.0 / float(textureSize(lamps, 0).x));
		float sodium = texture(lamps,location).r;
		// Break up the reflection of each lantern in the wet street.
		vec2 streak = position.xz*vec2(.21,1.78);
		float ripple = texture(wear,streak+vec2(.012,.074)*TIME).r;
		float pool = 1.-smoothstep(.31,.54,stain);
		float glint = smoothstep(.56,.86,ripple)*(.21+.79*pool);
		// Let the surface pigment absorb the lamp. Only the shallow pools
		// pick up a broken reflection under the rain.
		EMISSION = vec3(1.,.63,.34)*sodium*(.036+wash*.48+glint*.225);
		EMISSION += vec3(.028,.059,.093)*pool*(.12+glint*.65);
		EMISSION += vec3(.39,.57,.82)*lightning*glint*(.14+.42*pool);
	}
	ALBEDO = clamp(wash,vec3(.019),vec3(.91));
	ROUGHNESS = .94;
}
