/** Typewriter speed, characters per second. */
export const TYPE_SPEED = 40;
/** Extra pause after a sentence ends (".", "?", "!"), in seconds. */
export const SENTENCE_PAUSE = 0.25;

/**
 * Dialogue box layout in logical pixels (box x 16–624, y 264–348).
 * Text is Pixelify Sans: the name bold at NAME_SIZE, lines at TEXT_SIZE.
 */
export const DIALOGUE = {
  box: { x: 16, y: 264, w: 608, h: 84 },
  /** Portrait: crop drawn at 2× inside a 2 px frame. */
  portrait: { x: 26, scale: 2, frame: 2 },
  /** Text column when there is a portrait / when there isn't. */
  textX: { portrait: 90, none: 28 },
  textRight: 612,
  nameY: 270,
  nameSize: 10,
  textY: 285,
  textSize: 10,
  lineHeight: 15,
  maxLines: 3,
  /** Blinking "more" arrow, bottom-right. */
  more: { x: 609, y: 340 },
} as const;

/** Width available to the text, with or without a portrait. */
export function textWidth(hasPortrait: boolean): number {
  return DIALOGUE.textRight - (hasPortrait ? DIALOGUE.textX.portrait : DIALOGUE.textX.none);
}

/** Measures a string's width in logical pixels at the dialogue text size. */
export type Measure = (text: string) => number;

/**
 * Greedy word wrap. Words longer than a line are broken. Spaces at line
 * breaks are dropped; the lines rejoined with single spaces give the text.
 */
export function wrapText(text: string, maxWidth: number, measure: Measure): string[] {
  const words = text.split(/\s+/).filter(Boolean);
  const lines: string[] = [];
  let line = '';
  for (const word of words) {
    const candidate = line ? `${line} ${word}` : word;
    if (measure(candidate) <= maxWidth) {
      line = candidate;
      continue;
    }
    if (line) lines.push(line);
    line = word;
    // A single word wider than the box: break it by characters.
    while (measure(line) > maxWidth && line.length > 1) {
      let cut = line.length - 1;
      while (cut > 1 && measure(line.slice(0, cut)) > maxWidth) cut--;
      lines.push(line.slice(0, cut));
      line = line.slice(cut);
    }
  }
  if (line) lines.push(line);
  return lines;
}

/** Does a character end a sentence here (so the typewriter pauses)? */
function sentenceEnd(text: string, i: number): boolean {
  const ch = text[i]!;
  // Pause once after "..." or "?!", not inside the run; after a closing
  // quote rather than before it; never at the very end.
  if (ch === '"' || ch === '”') return i > 0 && '.?!'.includes(text[i - 1]!) && text[i + 1] === ' ';
  return '.?!'.includes(ch) && text[i + 1] === ' ';
}

/**
 * Reveals a line at TYPE_SPEED with a short pause after each sentence.
 * `shown` is the number of characters visible.
 */
export class Typewriter {
  private progress = 0;
  private pause = 0;

  constructor(readonly text: string) {}

  get shown(): number {
    return Math.floor(this.progress);
  }

  get done(): boolean {
    return this.progress >= this.text.length;
  }

  get visible(): string {
    return this.text.slice(0, this.shown);
  }

  update(dt: number, speed = 1): void {
    let t = dt * speed;
    while (t > 0 && !this.done) {
      if (this.pause > 0) {
        const p = Math.min(this.pause, t);
        this.pause -= p;
        t -= p;
        continue;
      }
      const before = this.shown;
      const step = Math.min(t, (before + 1 - this.progress) / TYPE_SPEED);
      this.progress = Math.min(this.text.length, this.progress + step * TYPE_SPEED);
      t -= step;
      // Snap float error so a whole character is exactly reached.
      if (Math.abs(this.progress - Math.round(this.progress)) < 1e-9) this.progress = Math.round(this.progress);
      if (this.shown > before && sentenceEnd(this.text, this.shown - 1)) this.pause = SENTENCE_PAUSE;
    }
  }

  complete(): void {
    this.progress = this.text.length;
    this.pause = 0;
  }
}

/**
 * Visible part of each wrapped line when `shown` characters of the original
 * text are revealed (lines are the text split at single spaces).
 */
export function visibleLines(lines: readonly string[], shown: number): string[] {
  let left = shown;
  return lines.map((line, i) => {
    const take = Math.max(0, Math.min(line.length, left));
    left -= line.length + (i < lines.length - 1 ? 1 : 0);
    return line.slice(0, take);
  });
}
