shader_type spatial;
render_mode cull_disabled;
uniform sampler2DArray states:source_color,filter_nearest,repeat_disable;
uniform vec2 state_grid;
uniform float weight;
uniform bool solo;
varying vec3 local;
void vertex(){local=VERTEX;}
vec4 flag_at(vec2 uv){
	vec2 tile=fract(uv)*state_grid;
	return texture(states,vec3(fract(tile),floor(tile.y)*state_grid.x+floor(tile.x)));
}
void fragment(){
	vec3 p=normalize(local);
	vec2 tex=vec2(atan(p.x,p.z)/TAU,-asin(p.y)/PI)+.5;
	vec2 dim=vec2(textureSize(states,0).xy)*state_grid;
	vec2 cell=tex*dim;
	vec2 d=fract(cell)-.5;
	vec2 uv=(floor(cell)+.5)/dim;
	vec4 state=flag_at(uv);
	vec3 paint=COLOR.rgb;
	if(state.a>.01) {
		vec4 edgeX=flag_at(uv+vec2(sign(d.x)/dim.x,0.));
		vec4 edgeY=flag_at(uv+vec2(0.,sign(d.y)/dim.y));
		float x=step(.03,length(edgeX-state))*abs(d.x);
		float y=step(.03,length(edgeY-state))*abs(d.y);
		float line=smoothstep(.41-weight*.17,.5,max(x,y));
		vec3 ink=mix(paint,state.rgb*(.64+.44*paint.g),.10+.44*weight);
		paint=mix(ink,state.rgb*1.17+vec3(.06),line);
	}
	if (solo) {
		// The alpha channel marks selected territory independently of its
		// flag colour, including nations with nearly identical colours.
		if (state.a>.3 && state.a<.7) {
			vec2 step_uv=sign(d)/dim;
			float x=step(.25,abs(flag_at(uv+vec2(step_uv.x,0.)).a-state.a))*abs(d.x);
			float y=step(.25,abs(flag_at(uv+vec2(0.,step_uv.y)).a-state.a))*abs(d.y);
			float line=smoothstep(.34-weight*.16,.48,max(x,y));
			paint=mix(mix(COLOR.rgb,state.rgb*1.08,.76),vec3(1.,.88,.51),line);
		} else {
			float gray=dot(COLOR.rgb,vec3(.24,.6,.16));
			paint=mix(COLOR.rgb,vec3(gray)*vec3(.78,.96,1.),.77)*.67;
		}
	}
	ALBEDO=paint;
	ROUGHNESS=.94;
}
