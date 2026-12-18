shader_type canvas_item;
// Living water, grass and trees on a baked background chunk (living-water prompt §2).
// TEXTURE is the art chunk, fx_tex the matching fx chunk: R class, G flow angle, B distance.
// Everything works on whole map pixels (p = chunk_origin + pixel), time `t` is stepped to
// 12 per second by the script, transparency is Bayer-dithered, and no effect brightens a
// pixel by more than +28/255 over the art it shows. motion_level: 0 off (the art exactly),
// 0.5 reduced (half amplitude), 1 full. Reusable: a scene only supplies its fx chunks.

#include "res://shaders/world_fx.gdshaderinc"

uniform sampler2D fx_tex : filter_nearest;
// The art chunk again as a uniform, so helper functions can read neighbours (TEXTURE
// cannot be passed to a function on every renderer).
uniform sampler2D art_tex : filter_nearest;
uniform vec2 chunk_origin = vec2(0.0);
uniform vec2 wind_dir = vec2(1.0, 0.0);
uniform float wind_strength = 0.6;
uniform float motion_level = 1.0;
uniform float t = 0.0;
// Debug (F1): effect groups and the class view.
uniform bool fx_water = true;
uniform bool fx_grass = true;
uniform bool fx_trees = true;
uniform bool show_classes = false;
// The lake strip below the moon where single pixels sparkle: x centre, half width (map px).
uniform vec2 moon_path = vec2(2080.0, 110.0);

const int C_GRASS = 1;
const int C_FOLIAGE = 2;
const int C_LAKE = 3;
const int C_RIVER = 4;
const int C_MARSH = 5;
const int C_FALLS = 6;
const int C_REEDS = 8;
const int C_LILY = 9;
const int C_CROPS = 10;

const vec3 WATER_HI = vec3(0.6039, 0.6902, 0.7686);   // #9AB0C4
const vec3 FOAM = vec3(0.7686, 0.8157, 0.8549);       // #C4D0DA
const vec3 MOON_LEAF = vec3(0.2902, 0.4157, 0.3529);  // #4A6A5A
const vec3 GRASS_TIP = vec3(0.3686, 0.4784, 0.2902);  // #5E7A4A
const vec3 FLOWER_WHITE = vec3(0.7843, 0.7843, 0.7216); // #C8C8B8
const vec3 FLOWER_GOLD = vec3(0.7882, 0.6627, 0.3804);  // #C9A961
const float CAP = 28.0 / 255.0;
const float FX_TAU = 6.28318530718;

int cls_at(vec2 lp, vec2 csz) {
	vec2 q = clamp(lp, vec2(0.0), csz - 1.0);
	return int(round(texture(fx_tex, (q + 0.5) / csz).r * 255.0));
}

vec4 art_at(vec2 lp, vec2 csz) {
	vec2 q = clamp(lp, vec2(0.0), csz - 1.0);
	return texture(art_tex, (q + 0.5) / csz);
}

// The art pixel `off` away when it has the same class (silhouettes never smear), else `own`.
vec3 same_class(vec2 lp, vec2 off, vec2 csz, int cls, vec3 own) {
	if (off == vec2(0.0)) return own;
	if (cls_at(lp + off, csz) != cls) return own;
	return art_at(lp + off, csz).rgb;
}

// Moves `c` by `amount` of the way towards `target`, dithered: either all or nothing per pixel.
vec3 dmix(vec3 c, vec3 target, float amount, vec2 p) {
	return fx_bayer(p) < amount ? mix(c, target, 0.5) : c;
}

vec3 brighten(vec3 c, float v) {
	return c + vec3(v / 255.0);
}

float gust(vec2 p) {
	return fx_noise((p - wind_dir * t * 14.0) * 0.012);
}

vec3 debug_color(int c) {
	if (c == C_GRASS) return vec3(0.45, 0.75, 0.35);
	if (c == C_FOLIAGE) return vec3(0.12, 0.38, 0.16);
	if (c == C_LAKE) return vec3(0.15, 0.35, 0.85);
	if (c == C_RIVER) return vec3(0.2, 0.8, 0.9);
	if (c == C_MARSH) return vec3(0.5, 0.3, 0.75);
	if (c == C_FALLS) return vec3(1.0);
	if (c == C_REEDS) return vec3(0.5, 0.5, 0.15);
	if (c == C_LILY) return vec3(0.1, 0.6, 0.55);
	if (c == C_CROPS) return vec3(0.8, 0.6, 0.2);
	return vec3(0.0);
}

void fragment() {
	vec2 csz = vec2(textureSize(TEXTURE, 0));
	vec2 lp = floor(UV * csz);
	vec2 p = chunk_origin + lp;
	vec4 own = texture(TEXTURE, UV);
	vec4 fx = texture(fx_tex, UV);
	int cls = int(round(fx.r * 255.0));
	if (show_classes) {
		COLOR = cls == 0 ? vec4(own.rgb * 0.35, 1.0) : vec4(debug_color(cls), 1.0);
	} else if (motion_level <= 0.0 || cls == 0) {
		COLOR = own;
	} else {
		float a = motion_level;
		vec3 base = own.rgb;   // the art pixel shown (may be a neighbour after an offset)
		vec3 col = base;
		bool water = cls == C_LAKE || cls == C_RIVER || cls == C_MARSH || cls == C_FALLS || cls == C_LILY;
		if (water && fx_water) {
			float dist = fx.b * 255.0 / 8.0;  // px to the nearest shore
			if (cls == C_RIVER) {
				float ang = fx.g * FX_TAU;
				vec2 f = vec2(cos(ang), sin(ang));
				vec2 n = vec2(-f.y, f.x);
				float u = dot(p, f);
				float v = dot(p, n);
				float speed = mix(7.0, 5.0, clamp(dist / 12.0, 0.0, 1.0));
				if (dist >= 2.0) {
					float w = round(sin(v * 0.9 + t * 4.0) * a);
					base = same_class(lp, round(n * w), csz, cls, base);
				}
				col = base;
				float r = fx_noise(vec2((u - t * speed) * 0.18, v * 0.55));
				if (r > 0.72) {
					col = dmix(col, WATER_HI, mix(0.30, 0.45, (r - 0.72) / 0.28) * a, p);
				} else if (r < 0.25) {
					col = brighten(col, -mix(10.0, 14.0, (0.25 - r) / 0.25) * a);
				}
				if (dist <= 1.0 && fx_hash(vec2(round(u - t * speed), round(v)) + vec2(911.0, 37.0)) < a / 6.0) {
					col = mix(col, FOAM, 0.5);
				}
			} else if (cls == C_LAKE) {
				if (fx_luma(base) > 0.45 && fx_hash(vec2(p.y * 0.5, 7.0) + vec2(13.0, 0.0)) < a + 0.01) {
					float ph = fx_hash(vec2(p.y, floor(t * 4.0)));
					float dx = ph < 0.33 ? -1.0 : (ph < 0.66 ? 0.0 : 1.0);
					base = same_class(lp, vec2(dx, 0.0), csz, cls, base);
				}
				col = base;
				float sa = fx_noise(vec2(p.x * 0.12 + t * 0.8, p.y * 0.45));
				float sb = fx_noise(vec2(p.x * 0.09 - t * 0.5, p.y * 0.38 + t * 0.2));
				float hi = max(sa, sb);
				if (hi > 0.78) {
					float k = mix(14.0, 22.0, (hi - 0.78) / 0.22) * a / 255.0;
					col += k * vec3(0.85, 0.95, 1.0);
				} else if (min(sa, sb) < 0.2) {
					col = brighten(col, -8.0 * a);
				}
				if (dist <= 2.0) {
					float pulse = sin(FX_TAU * t / 2.4 + fx_noise(p * 0.05) * FX_TAU * 2.0);
					if (pulse > 0.55) col = dmix(col, WATER_HI, 0.35 * a, p);
				}
				if (abs(p.x - moon_path.x) < moon_path.y) {
					float grp = floor(t * 12.0 / 2.5 + fx_hash(p + vec2(5.0, 71.0)) * 7.0);
					if (fx_hash(p + vec2(grp * 17.0, grp * 3.0)) < 0.008 * a) col = mix(col, FOAM, 0.6);
				}
			} else if (cls == C_MARSH) {
				float s = fx_noise((p - vec2(t * 0.6, t * 0.25)) * 0.05);
				if (s > 0.5) col -= vec3(8.0, 5.0, 8.0) / 255.0 * a * (s - 0.5) * 2.0;
				// A slow dark swell crosses every 8 s (a large noise-bent band at 300 px/s).
				float band = p.x + p.y * 0.5 + fx_noise(p * 0.006) * 160.0 - mod(t, 8.0) * 300.0 - 1800.0;
				if (abs(band) < 40.0) col = brighten(col, -10.0 * a);
			} else if (cls == C_FALLS) {
				vec2 off = vec2(0.0, -mod(t * 48.0, 12.0));
				base = same_class(lp, round(off * a), csz, cls, base);
				col = base;
				float h = fx_hash(vec2(p.x, 3.0));
				float len = 3.0 + floor(h * 4.0);
				if (mod(p.y - t * 60.0 + h * 97.0, 24.0) < len && fx_hash(vec2(p.x, 9.0)) < 0.4) {
					col = dmix(col, FOAM, 0.6 * a, p);
				}
				if (cls_at(lp + vec2(0.0, 1.0), csz) != C_FALLS) {
					col = dmix(col, FOAM, (0.4 + 0.2 * fx_hash(p + vec2(floor(t * 12.0)))) * a, p + vec2(floor(t * 12.0), 0.0));
				}
			} else if (cls == C_LILY) {
				col = brighten(col, 6.0 * a * sin(t * 2.0 + fx_hash(p) * FX_TAU));
			}
			// Churning foam on the water within 6 px below a waterfall's foot.
			if (cls != C_FALLS) {
				for (int k = 1; k <= 6; k++) {
					if (cls_at(lp - vec2(0.0, float(k)), csz) == C_FALLS) {
						if (fx_hash(p + vec2(floor(t * 12.0) * 31.0, 0.0)) < 0.5 * a) col = mix(col, FOAM, 0.5);
						break;
					}
				}
			}
		} else if (cls == C_REEDS && fx_water) {
			float dx = clamp(round(wind_strength * a * sin(p.x * 0.6 + t * 3.0 + gust(p) * 4.0)), -1.0, 1.0);
			base = same_class(lp, vec2(dx, 0.0), csz, cls, base);
			col = base;
		} else if ((cls == C_GRASS || cls == C_CROPS) && fx_grass) {
			float g = gust(p);
			float sx = wind_dir.x >= 0.0 ? -1.0 : 1.0;  // sample upwind: the pattern moves downwind
			if (cls == C_GRASS) {
				bool tip = fx_hash(p) < 0.18;
				bool root = !tip && fx_hash(p - vec2(0.0, 1.0)) < 0.10;
				if (tip && g > 0.6 && a >= 0.5) base = same_class(lp, vec2(sx, 0.0), csz, cls, base);
				col = base;
				if (tip) {
					col = mix(col, GRASS_TIP, 0.25) + vec3(8.0 / 255.0);
					if (g > 0.6) col = brighten(col, 10.0 * wind_strength * a);
				} else if (root) {
					col = brighten(col, -8.0);
				}
				// Flowers: open meadow only (all grass 6 px around), in noise patches, 1 in 250.
				if (fx_noise(p * 0.02) > 0.62 && fx_hash(p + vec2(17.0, 401.0)) < 0.004) {
					bool open = cls_at(lp + vec2(6.0, 0.0), csz) == C_GRASS && cls_at(lp - vec2(6.0, 0.0), csz) == C_GRASS
						&& cls_at(lp + vec2(0.0, 6.0), csz) == C_GRASS && cls_at(lp - vec2(0.0, 6.0), csz) == C_GRASS;
					if (open) col = mix(base, fx_hash(p + vec2(3.0)) < 0.5 ? FLOWER_WHITE : FLOWER_GOLD, 0.7);
				}
			} else {
				if (g > 0.6 && a >= 0.5) base = same_class(lp, vec2(sx, 0.0), csz, cls, base);
				col = base;
				if (g > 0.6) col = brighten(col, 14.0 * wind_strength * a);
			}
		} else if (cls == C_FOLIAGE && fx_trees) {
			float edge = fx.b * 255.0 / 16.0;  // px to the leaf edge
			float g = gust(p);
			if (edge >= 2.0 && g > 0.6 && a >= 0.5) {
				float dx = sin(p.y * 0.7 + t * 6.0) > 0.0 ? 1.0 : -1.0;
				base = same_class(lp, vec2(dx, 0.0), csz, cls, base);
			}
			col = base;
			float cell = fx_hash(floor(p / 2.0) + vec2(31.0, 7.0));
			col = brighten(col, cell < 0.33 ? -8.0 : (cell < 0.66 ? 0.0 : 6.0));
			if (edge <= 1.0) {
				if (cls_at(lp - vec2(0.0, 1.0), csz) != C_FOLIAGE) col = mix(col, MOON_LEAF, 0.3) + vec3(10.0 / 255.0);
				else if (cls_at(lp + vec2(0.0, 1.0), csz) != C_FOLIAGE) col = brighten(col, -10.0);
			} else if (g > 0.6 && fx_hash(p + vec2(77.0, 5.0)) < 1.0 / 40.0) {
				float s = floor(t * 4.0);  // every 3 steps of 12
				col = brighten(col, (mod(s + floor(fx_hash(p) * 2.0), 2.0) < 1.0 ? 6.0 : -6.0) * a);
			}
		}
		// Night: an effect never lights a pixel more than +28 over the art it shows.
		col = clamp(min(col, base + vec3(CAP)), vec3(0.0), vec3(1.0));
		COLOR = vec4(col, own.a);
	}
}
