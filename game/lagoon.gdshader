shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D relief : filter_linear, repeat_enable;
uniform sampler2D habitat : filter_nearest, repeat_enable;
uniform sampler2D tiles : filter_linear, repeat_enable;
uniform sampler2D drainage : filter_nearest, repeat_enable;
uniform bool flowing;
uniform sampler2DArray states : source_color, filter_nearest, repeat_disable;
uniform vec2 state_grid;
uniform sampler2D metric : source_color, filter_nearest, repeat_enable;
uniform bool tiled;
uniform bool chart;
uniform bool political;
uniform bool solo;
uniform float clock;
uniform float view_distance;
varying vec3 globe_pos;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(.1031, .1030, .0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise2(vec2 p) {
	vec2 f = fract(p);
	vec2 u = f*f*(3.-2.*f);
	vec2 i = floor(p);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),u.x),
		mix(hash(i+vec2(0.,1.)),hash(i+vec2(1.)),u.x),u.y);
}

void vertex(){
	if(tiled){
		vec3 dir=normalize(VERTEX);
		vec2 uv=vec2(atan(dir.x,dir.z)/TAU,-asin(clamp(dir.y,-1.,1.))/PI)+.5;
		// Resident tiles replace this coarse surface with actual facets.
		// Make room for their rock faces and for the flat ocean at ports.
		float detail=smoothstep(.02,.45,textureLod(tiles,uv,0.).r);
		float alt=textureLod(relief,uv,0.).g*20.;
		if(textureSize(relief,0).x>1024){
			// The coarse sphere spans up to four simulation cells per edge.
			// Filter a four-corner footprint to retain narrow crests.
			vec2 d=vec2(.25/1024.,.25/512.);
			vec4 stops=vec4(textureLod(relief,uv+d,0.).g,textureLod(relief,uv-d,0.).g,
				textureLod(relief,uv+vec2(-d.x,d.y),0.).g,textureLod(relief,uv+vec2(d.x,-d.y),0.).g);
			alt=mix(alt,dot(stops,vec4(5.)),.63);
		}
		VERTEX+=dir*max(alt-.38,0.)*smoothstep(1.3,2.5,alt)*(1.-detail);
	}
	globe_pos=VERTEX;
}

vec3 surface_color(vec2 p, float h, float t) {
	float rip = noise2(p*vec2(1.2,2.2)+vec2(-t*.34,t*.16));
	float detail = noise2(p*.33-vec2(0.,t*.07));
	float shore = h+0.37*(rip-.5)+.22*sin(t*1.8+p.x*.71+p.y*.85);
	float depth = clamp((shore+3.5)/4.0,0.,1.);
	float broad = noise2(p*.09+vec2(t*.015,.11));
	vec3 water = mix(vec3(.043,.235,.47),vec3(.035,.47,.68),.60*broad + .4*detail);
	water = mix(water,vec3(.11,.77,.78),smoothstep(.12,.79,depth));
	water = mix(water,vec3(.56,.91,.79),smoothstep(.70,1.1,depth));
	water += .028*floor(rip*3.) + (broad-.5)*.061;
	float crest = smoothstep(.08,.33,shore)+.36*(1.-smoothstep(.025,.09,abs(shore+.35)));
	water=mix(water,vec3(.91,1.,.93),clamp(crest,0.,.96));
	vec2 grid=vec2(p.x*.7+p.y*.21,p.y*2.-p.x*.66);
	grid.x+=.21*sin(t+grid.y);
	float s=hash(floor(grid));
	float light=max(0.,sin(t*1.65+53.*s));
	vec2 g=abs(fract(grid)-.5);
	float fleck=1.-smoothstep(.68,1.,g.x*3.9+g.y*9.0);
	water+=vec3(.66,.65,.49)*fleck*smoothstep(.83,.95,s)*light;
	return water;
}

float level_at(vec2 uv){
	return round(texture(relief,uv).r*10.-3.);
}

vec4 flag_at(vec2 uv){
	vec2 tile=fract(uv)*state_grid;
	return texture(states,vec3(fract(tile),floor(tile.y)*state_grid.x+floor(tile.x)));
}

vec3 continent(vec2 uv,vec2 dx,float h,vec3 normal) {
	const vec3 tones[12]=vec3[12](
		vec3(.69,.76,.37),vec3(.96,.83,.57),vec3(.63,.79,.35),vec3(.41,.69,.31),
		vec3(.21,.58,.33),vec3(.91,.68,.4),vec3(.81,.77,.38),vec3(.31,.55,.44),
		vec3(.57,.67,.58),vec3(.89,.95,.95),vec3(.67,.61,.54),vec3(.46,.68,.41));
	int biome=clamp(int(round(texture(habitat,uv).r*255.)),0,11);
	vec3 c=tones[biome];
	if(h<1.5 && biome!=8 && biome!=9 && biome!=11){ c=tones[1]; }
	if(h>5.5 && biome!=9){ c=tones[10]; }
	if(h>6.5){ c=mix(c,vec3(.75,.85,.93),.86); }
	vec2 x=vec2(dx.x,0.);
	vec2 y=vec2(0.,dx.y);
	// Orbital lighting follows whole ridges rather than individual
	// boulders. Blend toward the unperturbed elevation over a wider stencil.
	float orbit=smoothstep(155.,940.,view_distance);
	vec2 footprint=mix(vec2(1.),vec2(3.25),orbit);
	vec2 e=texture(relief,uv+x*footprint).rg;
	vec2 w=texture(relief,uv-x*footprint).rg;
	vec2 n=texture(relief,uv-y*footprint).rg;
	vec2 s=texture(relief,uv+y*footprint).rg;
	vec2 slope=mix(vec2(e.g-w.g,s.g-n.g)*8.,
		vec2(e.r-w.r,s.r-n.r)*2.2+vec2(e.g-w.g,s.g-n.g)*1.23,orbit);
	float sun=dot(normalize(vec3(slope,1.)),normalize(vec3(.71,.54,1.)));
	// Hash whole cells. Sub-unit UVs produce a diagonal sawtooth instead
	// of independent samples, particularly visible on quiet grasslands.
	float grain=hash(floor(uv/dx))-.5;
	float alpine=smoothstep(3.6,6.3,h);
	float shade=mix(.79+.29*sun,.68+.49*sun,alpine);
	float shade_side=max(0.,.5*(w.r+n.r)-.1*(h+3.));
	c*=clamp(shade-.28*orbit*shade_side,.52,1.14)+grain*.024;
	if(political){
		vec4 a=flag_at(uv);
		if(solo && abs(a.a-.5)>.1){
			c=mix(c,dot(c,vec3(.23,.65,.12))*vec3(.78,.96,1.),.78)*.68;
		} else if(a.a>.01) {
			float edge=max(max(length(flag_at(uv+x)-a),length(flag_at(uv-x)-a)),
				max(length(flag_at(uv+y)-a),length(flag_at(uv-y)-a)));
			c=mix(c,a.rgb,solo?.78:.56);
			c=mix(c,solo?vec3(1.,.85,.38):a.rgb*1.14+.05,step(.04,edge)*(solo?.94:.62));
		}
	}
	if(chart){ c=texture(metric,uv).rgb; }
	return c*(.74+.31*max(0.,dot(normal,normalize(vec3(-.45,.52,.77)))));
}

float river(vec2 p,vec2 uv){
	int mask=int(round(texture(drainage,uv).r*255.));
	vec2 at=fract(p)-.5;
	float width=clamp(fwidth(p.y)*.48,.13,.36);
	float d=1.;
	if((mask&1)!=0){ d=min(d,length(vec2(at.x,max(0.,at.y)))); }
	if((mask&2)!=0){ d=min(d,length(vec2(min(0.,at.x),at.y))); }
	if((mask&4)!=0){ d=min(d,length(vec2(at.x,min(0.,at.y)))); }
	if((mask&8)!=0){ d=min(d,length(vec2(max(0.,at.x),at.y))); }
	return 1.-smoothstep(width*.63,width,d);
}

void fragment() {
	vec3 dir=normalize(globe_pos);
	vec2 uv=vec2(atan(dir.x,dir.z)/6.2831853,-asin(clamp(dir.y,-1.,1.))/3.14159265)+.5;
	vec2 dims=vec2(textureSize(relief,0));
	vec2 p=uv*dims;
	float h=texture(relief,uv).r*10.-3.;
	h=mix(h,-4.,smoothstep(.49,.57,abs(uv.y-.5)));
	vec2 tile_uv=(floor(p)+.5)/dims;
	float land=tiled?level_at(tile_uv):0.;
	vec3 water;
	if(land>0.5) {
		water=continent(tile_uv,1./dims,land,NORMAL);
		if(flowing && !chart) {
			water=mix(water,vec3(.09,.54,.79),river(p,tile_uv));
		}
	} else {
	water=surface_color(p,h,clock);
	// Blend the two copies of the ocean across the longitude seam.
	if(p.x<12.) {
		water=mix(surface_color(p+vec2(dims.x,0.),h,clock),water,smoothstep(0.,12.,p.x));
	}
	water *= .71+.29*clamp(dot(NORMAL, normalize(vec3(-.4,.6,.7))),0.,1.);
	}
	vec3 halo=mix(vec3(.28,.55,.56),vec3(.14,.21,.27),smoothstep(3.,6.,land));
	water+=halo*pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
	if (!OUTPUT_IS_SRGB) { water = pow(max(water, vec3(0.)),vec3(2.2)); }
	ALBEDO=water;
}

