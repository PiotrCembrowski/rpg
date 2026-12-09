import { readFileSync } from 'node:fs';
import { inflateSync } from 'node:zlib';

/**
 * Minimal decoder for non-interlaced greyscale PNGs (colour type 0, bit
 * depth 1 or 8) — enough to read walkmask.png and lightmap.png in tests
 * without adding an image library. Returns one byte (0–255) per pixel.
 */
export function readGrayPng(path: string): { width: number; height: number; data: Uint8Array } {
  const buf = readFileSync(path);
  let pos = 8;
  let width = 0, height = 0, depth = 0, type = 0, interlace = 0;
  const idat: Buffer[] = [];
  while (pos < buf.length) {
    const len = buf.readUInt32BE(pos);
    const kind = buf.toString('ascii', pos + 4, pos + 8);
    const body = buf.subarray(pos + 8, pos + 8 + len);
    if (kind === 'IHDR') {
      width = body.readUInt32BE(0);
      height = body.readUInt32BE(4);
      depth = body[8]!;
      type = body[9]!;
      interlace = body[12]!;
    } else if (kind === 'IDAT') idat.push(body);
    pos += 12 + len;
  }
  if (type !== 0 || interlace !== 0 || (depth !== 1 && depth !== 8)) {
    throw new Error(`${path}: only non-interlaced greyscale 1/8-bit PNGs are supported`);
  }
  const raw = inflateSync(Buffer.concat(idat));
  const stride = Math.ceil((width * depth) / 8);
  const bpp = 1; // filter unit: 1 byte for both depths
  const prev = new Uint8Array(stride);
  const cur = new Uint8Array(stride);
  const data = new Uint8Array(width * height);
  for (let y = 0; y < height; y++) {
    const f = raw[y * (stride + 1)]!;
    const line = raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1));
    for (let i = 0; i < stride; i++) {
      const a = i >= bpp ? cur[i - bpp]! : 0;
      const b = prev[i]!;
      const c = i >= bpp ? prev[i - bpp]! : 0;
      const x = line[i]!;
      let v: number;
      if (f === 0) v = x;
      else if (f === 1) v = x + a;
      else if (f === 2) v = x + b;
      else if (f === 3) v = x + ((a + b) >> 1);
      else {
        const p = a + b - c;
        const pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c);
        v = x + (pa <= pb && pa <= pc ? a : pb <= pc ? b : c);
      }
      cur[i] = v & 255;
    }
    for (let x = 0; x < width; x++) {
      data[y * width + x] = depth === 8 ? cur[x]! : (cur[x >> 3]! >> (7 - (x & 7))) & 1 ? 255 : 0;
    }
    prev.set(cur);
  }
  return { width, height, data };
}
