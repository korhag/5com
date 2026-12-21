shader_type canvas_item;
render_mode unshaded;

// The camera's world-space footprint maps screen UV to the ground. This pass
// also covers tall meshes and effects, unlike shading just the ground tiles.
uniform sampler2D knowledge : filter_linear, repeat_disable;
uniform sampler2D vapor : filter_linear, repeat_enable;
uniform vec2 corner;
uniform vec2 across;
uniform vec2 down;
uniform vec3 storm;

void fragment() {
	vec2 pos = corner + across * UV.x + down * UV.y;
	vec2 cell = pos + vec2(0.5);
	float span = float(textureSize(knowledge, 0).x);
	vec2 uv = cell / span;
	vec2 drift = vec2(TIME * 0.007, TIME * 0.003);
	float large = texture(vapor, pos*0.042+drift).r;
	vec2 rotated = vec2(0.83*pos.x-0.56*pos.y,0.56*pos.x+0.83*pos.y);
	float flecks = texture(vapor, rotated*0.089-drift*1.3).r;
	float noise = large*0.58+flecks*0.42;
	vec2 offset = vec2(large-0.5, flecks-0.5)*0.288/span;
	float sample0 = texture(knowledge, uv+offset).r;
	// Leave room for the heads of visible miniatures at the edge of sight.
	float above = texture(knowledge, uv + normalize(down)*0.768/span).r;
	float visibility = max(sample0, above*0.88);
	float seen = smoothstep(0.06,0.46,visibility);
	float live = smoothstep(0.51,0.96,visibility);
	vec3 mist = mix(vec3(.004,.012,.023), vec3(.058,.093,.149), smoothstep(.06,.95,noise));
	float outside = max(max(-cell.x,cell.x-span), max(-cell.y,cell.y-span));
	float edge = smoothstep(0.1,7.5,outside);
	float opacity = mix(1.0,0.56,seen)*(1.0-live);
	vec3 shade = mix(mist,vec3(.024,.042,.072),seen*.76);
	// Blend a little cold haze into the far street. HUD text and icons
	// render afterwards and keep their native contrast.
	vec2 radius = (UV - vec2(0.50,0.52)) * vec2(1.4,1.12);
	float vignette = smoothstep(0.10,0.92,dot(radius,radius));
	float veil = (1.0-smoothstep(.04,.55,UV.y)) * (.06 + .1*noise);
	vec3 air = mix(vec3(.105,.19,.30),vec3(.008,.018,.048),vignette);
	float layer = max(opacity,edge*0.60);
	float front = smoothstep(-.45,.72,dot(vec2(.5)-UV,storm.xy)+.33*(noise-.5));
	float gleam = storm.z*front*(.55+.45*noise);
	air += gleam*vec3(.48,.65,.89);
	shade += gleam*vec3(.065,.116,.21);
	float atmosphere = (1.0-layer)*(veil+.31*vignette+.15*gleam);
	float alpha = layer+atmosphere;
	COLOR = vec4((shade*layer+air*atmosphere)/max(alpha,.001),alpha);
}
