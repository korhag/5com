shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D weave : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D wear : filter_linear_mipmap, repeat_enable;
uniform sampler2D lamps : repeat_disable, filter_linear;
varying vec2 street;
varying float height;
varying vec3 rest_cm;

void vertex() {
	street = ((MODEL_MATRIX*vec4(VERTEX,1.)).xz+4.)* (6.0 / float(textureSize(lamps, 0).x));
	height = smoothstep(.01,.96,VERTEX.y);
	float depth = (COLOR.a-.5)*80.;
	rest_cm = vec3(UV*vec2(22.,33.)-depth*vec2(.6,.27),depth);
	// glTF stores linear vertex colors. OpenGL Compatibility also performs
	// lighting in display space, so move them there before interpolation.
	if (OUTPUT_IS_SRGB) {
		COLOR.rgb = pow(COLOR.rgb,vec3(1.0/2.2));
	}
}

void fragment() {
	// The two masks travel with the skinned garment. Fine cloth, heavy
	// waxed canvas and broken field dye share the same texture samples.
	// Cross the two projections in the rest pose. The second supplies
	// detail along the depth axis where the first would leave streaks.
	vec2 dye_uv = UV*vec2(.4,.61);
	vec2 cross_uv = vec2(dot(rest_cm,vec3(-.6,-.27,1.)),dot(rest_cm.xy,vec2(.41,-.91)))*.019;
	float mottling = texture(wear,dye_uv).r;
	float across = texture(wear,cross_uv).r;
	float rub = texture(wear,dye_uv*2.8+vec2(.37,.61)).r;
	float cloth = UV2.x;
	float field = UV2.y;
	float grain = texture(weave,UV).g;
	vec3 dye = COLOR.rgb;
	float patch = mottling*.44+across*.41+rub*.15;
	dye *= mix(vec3(1.), mix(vec3(.60,.63,.61),vec3(1.14,1.10,.98),smoothstep(.38,.5,patch)),field);
	dye = mix(dye,vec3(.50,.45,.33),field*smoothstep(.56,.65,patch)*.43);
	dye *= 1.0 + cloth*(.46*(rub-.5)+.24*(mottling+across-1.)+1.16*(grain-.9));
	// Dry dirt collects at the hem and cuffs. Skin and hardware are
	// excluded, as are the small squad and medical patches.
	float dirt = cloth*(1.-smoothstep(4.,106.,rest_cm.y))*smoothstep(.38,.67,rub)*.31;
	dye = mix(dye,vec3(.35,.30,.24),dirt);
	ALBEDO = dye;
	ROUGHNESS = .98;
	SPECULAR = 0.;

	// Diffuse skylight comes from above and one side. Use world normals
	// so orbiting the tactical camera cannot put a shine on the silhouette.
	vec3 n = normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	float up = clamp(n.y*.65+.44,.0,1.);
	float key = max(0.,dot(n,vec3(-.48,.74,.47)));
	vec3 bounce = vec3(.19,.185,.18)+vec3(.23,.254,.28)*up+vec3(.36,.36,.34)*key;
	// Estimate the direction to the closest lamp from its baked falloff.
	// The existing map has six texels per tile at every board size.
	vec2 step_uv = vec2(2.0/float(textureSize(lamps,0).x),0.);
	float warm = texture(lamps,street).r;
	vec2 slope = vec2(texture(lamps,street+step_uv).r-texture(lamps,street-step_uv).r,
	                  texture(lamps,street+step_uv.yx).r-texture(lamps,street-step_uv.yx).r);
	vec3 light_dir = normalize(vec3(slope.x,.27,slope.y));
	float lambert = max(0.,dot(light_dir,n));
	bounce += warm*vec3(.68,.405,.205)*(.19+.81*lambert);
	EMISSION = dye*bounce*mix(.66,1.,height);
}
