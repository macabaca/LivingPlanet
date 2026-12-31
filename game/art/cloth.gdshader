shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Only the enamel and cloth faces have a half-alpha vertex pigment. Their
// final hue comes from the country's instance data, never the material ID.
varying vec3 pigment;
void vertex() {
	pigment = COLOR.rgb;
	if (COLOR.a < 0.75) {
		pigment *= INSTANCE_CUSTOM.rgb;
	}
}

void fragment() {
	ALBEDO = pigment;
	ROUGHNESS = 0.93;
}
