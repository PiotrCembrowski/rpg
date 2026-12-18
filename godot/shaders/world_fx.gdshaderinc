// Shared by world_fx.gdshader (and any later scene fx shader): an integer hash, value
// noise and the 4×4 Bayer matrix, all on whole map pixels so nothing seams at chunk edges.

uint fx_hash_u(uvec2 v) {
	uint h = v.x * 1664525u + v.y * 1013904223u + 374761393u;
	h ^= h >> 16u;
	h *= 2146121005u;
	h ^= h >> 15u;
	h *= 2221713035u;
	h ^= h >> 16u;
	return h;
}

// 0..1 from a whole-pixel position (negative values wrap, which is fine for a hash).
float fx_hash(vec2 p) {
	return float(fx_hash_u(uvec2(ivec2(floor(p))))) / 4294967295.0;
}

// Smooth value noise, 0..1, one lattice point per unit.
float fx_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	float a = fx_hash(i);
	float b = fx_hash(i + vec2(1.0, 0.0));
	float c = fx_hash(i + vec2(0.0, 1.0));
	float d = fx_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// The 4×4 Bayer threshold of a map pixel, (n + 0.5) / 16.
float fx_bayer(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int m[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[y * 4 + x]) + 0.5) / 16.0;
}

float fx_luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}
