shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D swell : repeat_enable, filter_linear_mipmap;
uniform float fine_wave = 0.0;
uniform float width = 32.;
uniform float lightning = 0.;
uniform vec3 shallows : source_color = vec3(0.072,0.18,0.245);
uniform vec3 deep : source_color = vec3(0.031,0.083,0.154);
uniform vec3 seafoam : source_color = vec3(0.60,0.68,0.69);
varying vec2 position;

void vertex() {
	position = VERTEX.xz;
}

void fragment() {
	vec2 p = position;
	float coast = max(max(-.5-p.y,p.x-width+.5),max(-.5-p.x,p.y-width+.5));
	float t = TIME * 0.057;
	vec2 aligned = vec2(p.x*0.73 - p.y*0.68, p.x*0.68 + p.y*0.73);
	float ripple = texture(swell, aligned * vec2(0.092,0.39) + vec2(t,-t)).r;
	float wash = texture(swell, aligned * vec2(0.057,0.134) - vec2(t*0.35,t*1.45)).r;
	float crest = texture(swell,aligned*vec2(.18,.88)+vec2(-t*1.75,t*.31)).r;
	float foam = ripple*.46 + wash*.34 + crest*.2;
	float depth = smoothstep(0.0,12.0,coast+wash*4.0);
	vec3 base = mix(shallows,deep,depth);
	float shimmer = smoothstep(0.604,0.80,foam) * (0.37+fine_wave*0.14);
	float edge = 1.0 - smoothstep(0.01,0.33,coast + (wash-0.5)*1.02);
	float under_pier = 1.0-smoothstep(0.0,0.87,coast);
	base *= 0.51+foam*.91-under_pier*.45;
	base += vec3(0.05,0.058,0.06) * smoothstep(0.5,0.65,foam);
	float drift = smoothstep(.52,.84,crest)*smoothstep(.29,.55,wash);
	shimmer += drift*(.08+.13*under_pier);
	base += vec3(.22,.16,.075)*smoothstep(.37,.82,wash)*smoothstep(.64,.75,ripple);
	ALBEDO = mix(base*vec3(.49,.57,.69),seafoam*.76,max(edge*.52,shimmer));
	ALBEDO += vec3(.44,.67,.96)*lightning*(.08+shimmer+drift*.63);
}
