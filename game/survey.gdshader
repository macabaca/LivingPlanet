shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D data_map : source_color, filter_nearest, repeat_disable;
varying vec3 point;
void vertex() {
	point=VERTEX;
}
void fragment(){
	vec3 p=normalize(point);
	vec2 coords=vec2(atan(p.x,p.z)/TAU, -asin(p.y)/PI)+.5;
	vec3 metric=texture(data_map,coords).rgb;
	if(dot(metric,metric)<.0001) { metric=vec3(.19,.38,.45); }
	float shade=.76+.24*max(0.,dot(normalize(vec3(-.32,.53,.79)),NORMAL));
	ALBEDO=metric*shade;
}
