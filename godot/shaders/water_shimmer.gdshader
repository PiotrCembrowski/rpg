shader_type canvas_item;
render_mode blend_add;
// World map water shimmer (section 11.1): where the mask is white, now and then brighten
// single pixels along slow diagonal ripple bands by up to +18/255. About 0.5% of water
// pixels are lit at any moment. Drawn on a full-size rect over the art; `t` is set by the
// script (frozen in capture mode).

uniform sampler2D mask : filter_nearest;
uniform float t = 0.0;
uniform float amount = 0.0706; // 18 / 255
uniform float band_width = 0.9; // sin above this is a ripple band (~14% of pixels)
uniform float density = 0.035;  // share of band pixels lit (14% × 3.5% ≈ 0.5%)

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 px = floor(UV * vec2(textureSize(mask, 0)));
	if (texture(mask, UV).r < 0.5) discard;
	float band = sin((px.x + px.y * 2.0) * 0.09 - t * 0.6);
	if (band < band_width) discard;
	float tick = floor(t * 2.0);
	if (hash(px + vec2(tick * 17.0, tick * 31.0)) > density) discard;
	float k = (band - band_width) / (1.0 - band_width);
	COLOR = vec4(vec3(amount * (0.5 + 0.5 * k)), 1.0);
}
