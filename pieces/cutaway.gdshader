shader_type spatial;
render_mode diffuse_lambert, specular_disabled, depth_prepass_alpha;

// A per-instance override leaves the cached wall mesh and adjacent sections
// untouched, including in the Compatibility renderer.
uniform float fade : hint_range(0., 1.) = 0.;
varying float height;

void vertex() {
	height = VERTEX.y;
}

void fragment() {
	float ghost = smoothstep(.13, .43, height) * fade;
	ALBEDO = mix(COLOR.rgb, vec3(.31,.46,.48), ghost*.66);
	ALPHA = mix(1., .08, ghost);
}
