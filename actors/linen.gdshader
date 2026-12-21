shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D weave : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D lamps : repeat_disable, filter_linear;
varying vec2 street;
varying float height;

void vertex() {
	street = ((MODEL_MATRIX*vec4(VERTEX,1.)).xz+4.)* (6.0 / float(textureSize(lamps, 0).x));
	height = smoothstep(.05,1.32,VERTEX.y);
	// glTF stores linear vertex colors. OpenGL Compatibility also performs
	// lighting in display space, so move them there before interpolation.
	if (OUTPUT_IS_SRGB) {
		COLOR.rgb = pow(COLOR.rgb,vec3(1.0/2.2));
	}
}

void fragment() {
	ALBEDO = COLOR.rgb * texture(weave, UV).rgb;
	float rim = (1.0-max(dot(NORMAL,VIEW),0.0));
	float warmth = texture(lamps,street).r;
	// Keep shoulders and colored uniforms legible against wet blue paving.
	EMISSION = (.24+.76*height)*(vec3(.18,.33,.49)*rim*rim+ALBEDO*.63+vec3(.018,.025,.027));
	EMISSION += vec3(1.,.53,.18)*warmth*(.04+ALBEDO*.67);
	ROUGHNESS = .9;
}
