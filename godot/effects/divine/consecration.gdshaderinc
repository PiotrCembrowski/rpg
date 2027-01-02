#include "res://effects/divine/noise.gdshaderinc"
// x = age, y = radiance, z = disintegration, w = direction of release.
uniform vec4 consecration = vec4(0.);
uniform vec4 divine_gold : source_color = vec4(1.,.84,.42,1.);
uniform vec4 divine_core : source_color = vec4(1.,.99,.94,1.);
vec4 kindle(vec4 paint, vec2 px, float height) {
	if (consecration.y<=0. && consecration.z<=0.) return paint;
	float t=consecration.x;
	vec2 q=px*.047;
	float vein=silk(q+silk(q*1.6)*.8);
	float fissure=1.-smoothstep(.012,.065,abs(vein-.5));
	float fuel=silk(q*.67+vec2(0.,t*1.67));
	float glow=consecration.y*(fissure*.92+fuel*fuel*.49);
	float fade=1.;
	if (consecration.z>0.) {
		float sweep=mix(height,1.-height,consecration.w);
		float edge=.45*sweep+.35*vein+.2*silk(q*3.1)-consecration.z*1.12;
		fade=smoothstep(-.02,.022,edge);
		glow+=1.35*(1.-smoothstep(0.,.14,edge));
	}
	paint.rgb=mix(paint.rgb,divine_gold.rgb,min(.88,glow*.84));
	paint.rgb+=divine_core.rgb*smoothstep(.6,1.3,glow)*.72;
	paint.a*=fade;
	return paint;
}
