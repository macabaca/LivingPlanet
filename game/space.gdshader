shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(.1031,.103,.0973));
	p3 += dot(p3,p3.yzx+33.33);
	return fract((p3.x+p3.y)*p3.z);
}
uniform vec2 drift;
uniform float offset_x;
uniform float halo;
void fragment() {
	vec2 p = (SCREEN_UV-.5)*vec2(VIEWPORT_SIZE.x/VIEWPORT_SIZE.y,1.);
	p.x-=offset_x;
	float f=length(p);
	vec3 c=mix(vec3(.019,.057,.128),vec3(.074,.235,.33),clamp(1.-f*.95-SCREEN_UV.y*.29,0.,1.));
	c+=vec3(.04,.24,.29)*exp(-abs(f-halo)*15.);
	c+=vec3(.018,.047,.079)*max(0.,sin(p.y*8.+p.x*5.+1.));
	vec2 cell=(p+drift)*48.;
	float v=hash(floor(cell));
	vec2 center=vec2(hash(floor(cell)+1.),hash(floor(cell)+3.))*.7+.15;
	float dotglow=smoothstep(.91,1.,v)*exp(-length(fract(cell)-center)*20.);
	c+=vec3(.79,.9,1.)*dotglow*(1.+.22*sin(TIME+v*104.));
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(c,vec3(2.2));
}

