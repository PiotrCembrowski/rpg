/** Tiny helper for building overlay DOM. */
export function el<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  props: { className?: string; text?: string; attrs?: Record<string, string> } = {},
  children: ReadonlyArray<Node | string> = [],
): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  if (props.className) node.className = props.className;
  if (props.text !== undefined) node.textContent = props.text;
  for (const [k, v] of Object.entries(props.attrs ?? {})) node.setAttribute(k, v);
  node.append(...children);
  return node;
}

const SVG_NS = 'http://www.w3.org/2000/svg';

/**
 * Pixel-art glyph as a crisp SVG: `rows` are strings where '#' is a filled
 * logical pixel. Sized in logical pixels via the overlay's --px.
 */
export function pixelGlyph(rows: readonly string[], className: string): SVGSVGElement {
  const h = rows.length;
  const w = Math.max(...rows.map((r) => r.length));
  const svg = document.createElementNS(SVG_NS, 'svg');
  svg.setAttribute('class', className);
  svg.setAttribute('viewBox', `0 0 ${w} ${h}`);
  svg.setAttribute('shape-rendering', 'crispEdges');
  svg.setAttribute('aria-hidden', 'true');
  svg.style.setProperty('--w', String(w));
  svg.style.setProperty('--h', String(h));
  let d = '';
  rows.forEach((row, y) => {
    for (let x = 0; x < row.length; x++) if (row[x] === '#') d += `M${x} ${y}h1v1h-1z`;
  });
  const path = document.createElementNS(SVG_NS, 'path');
  path.setAttribute('d', d);
  path.setAttribute('fill', 'currentColor');
  svg.append(path);
  return svg;
}

/** 5×7 gold cross cursor: vertical bar with the cross-bar on row 2. */
export const CROSS_CURSOR = ['..#..', '..#..', '#####', '..#..', '..#..', '..#..', '..#..'];
export const ARROW_LEFT = ['..#', '.##', '###', '.##', '..#'];
export const ARROW_RIGHT = ['#..', '##.', '###', '##.', '#..'];
export const ARROW_UP = ['..#..', '.###.', '#.#.#', '..#..', '..#..'];
export const ARROW_DOWN = ['..#..', '..#..', '#.#.#', '.###.', '..#..'];
