import { describe, expect, it } from 'vitest';
import { woffMeasure } from '../../test/fontMetrics';
import { getCutscene } from '../cutscene/cutscenes';
import type { Command } from '../cutscene/cutsceneTypes';
import { DIALOGUE, SENTENCE_PAUSE, textWidth, TYPE_SPEED, Typewriter, visibleLines, wrapText } from './dialogue';

const FONTS = new URL('../../../node_modules/@fontsource/pixelify-sans/files/', import.meta.url).pathname;
/** Pixelify Sans advance widths, as the browser lays the text out (kerning only ever narrows it). */
const measureText = woffMeasure(`${FONTS}pixelify-sans-latin-400-normal.woff`, DIALOGUE.textSize);
const measureName = woffMeasure(`${FONTS}pixelify-sans-latin-700-normal.woff`, DIALOGUE.nameSize);
/** Same slack DialogueView.wrap keeps. */
const wrapFor = (text: string, portrait: boolean) => wrapText(text, textWidth(portrait) - 2, measureText);
const mono: (s: string) => number = (s) => s.length * 6;

describe('wrapText', () => {
  it('fills lines greedily and keeps every word', () => {
    const lines = wrapText('aa bb cc dd ee', 30, mono);
    expect(lines).toEqual(['aa bb', 'cc dd', 'ee']);
    expect(lines.join(' ')).toBe('aa bb cc dd ee');
  });

  it('collapses runs of spaces and breaks words longer than a line', () => {
    expect(wrapText('  a   bb  ', 100, mono)).toEqual(['a bb']);
    expect(wrapText('abcdefghij', 24, mono)).toEqual(['abcd', 'efgh', 'ij']);
  });

  it('visibleLines reveals across line breaks', () => {
    const lines = ['aa bb', 'cc'];
    expect(visibleLines(lines, 3)).toEqual(['aa ', '']);
    expect(visibleLines(lines, 6)).toEqual(['aa bb', '']);
    expect(visibleLines(lines, 7)).toEqual(['aa bb', 'c']);
    expect(visibleLines(lines, 99)).toEqual(['aa bb', 'cc']);
  });
});

describe('Typewriter', () => {
  it('types at 40 characters a second', () => {
    const tw = new Typewriter('abcdefghijklmnopqrstuvwxyz abcdefghijklmn');
    tw.update(0.5);
    expect(tw.shown).toBe(TYPE_SPEED / 2);
    expect(tw.done).toBe(false);
  });

  it('pauses after a sentence ends, not inside "..." or at the very end', () => {
    const tw = new Typewriter('Go. Now');
    tw.update(3 / TYPE_SPEED + 1e-6);
    expect(tw.visible).toBe('Go.');
    tw.update(SENTENCE_PAUSE - 0.01);
    expect(tw.visible).toBe('Go.');
    tw.update(0.01 + 1 / TYPE_SPEED + 1e-6);
    expect(tw.visible).toBe('Go. ');

    const dots = new Typewriter('Wait... no');
    dots.update(7 / TYPE_SPEED + 1e-6);
    expect(dots.visible).toBe('Wait...');
    dots.update(SENTENCE_PAUSE + 1 / TYPE_SPEED);
    expect(dots.shown).toBe(8); // one pause, after the last dot
  });

  it('pauses after a closing quote too, and speeds up when held', () => {
    const tw = new Typewriter('"Go." Now');
    tw.update(5 / TYPE_SPEED + 1e-6);
    tw.update(SENTENCE_PAUSE / 2);
    expect(tw.visible).toBe('"Go."');
    const fast = new Typewriter('a'.repeat(80));
    fast.update(0.25, 4);
    expect(fast.shown).toBe(40);
  });

  it('complete() shows everything at once', () => {
    const tw = new Typewriter('One. Two.');
    tw.complete();
    expect(tw.done).toBe(true);
    expect(tw.visible).toBe('One. Two.');
  });
});

describe('dialogue box fits every line of the prologue', () => {
  const c = getCutscene('prologue_chapel');
  const says: Array<{ who: string; text: string }> = [];
  const choices: Array<{ who: string; options: string[] }> = [];
  const visit = (cmds: readonly Command[]) =>
    cmds.forEach((cmd) => {
      if (cmd.cmd === 'say') says.push(cmd);
      if (cmd.cmd === 'choice') {
        choices.push({ who: cmd.who, options: cmd.options.map((o) => o.text) });
        cmd.options.forEach((o) => visit(o.then));
      }
    });
  visit(c.script);
  const talk = Object.entries(c.afterControl.talk).map(([who, text]) => ({ who, text }));

  it('found the lines (21 spoken, 3 replies, 4 after-control lines)', () => {
    expect(says).toHaveLength(24);
    expect(talk).toHaveLength(4);
  });

  it.each([...says, ...talk].map((s) => [s.who, s.text] as const))('%s: "%s" wraps to at most 3 lines', (who, text) => {
    const portrait = c.cast[who]!.portrait !== null;
    const lines = wrapFor(text, portrait);
    expect(lines.length).toBeLessThanOrEqual(DIALOGUE.maxLines);
    for (const line of lines) expect(measureText(line)).toBeLessThanOrEqual(textWidth(portrait));
  });

  it('choice options fit one line each (after the cursor indent) and in the box', () => {
    for (const ch of choices) {
      expect(ch.options.length).toBeLessThanOrEqual(DIALOGUE.maxLines);
      const portrait = c.cast[ch.who]!.portrait !== null;
      for (const o of ch.options) expect(measureText(o)).toBeLessThanOrEqual(textWidth(portrait) - 7);
    }
  });

  it('names and titles fit on the name row', () => {
    for (const m of Object.values(c.cast)) {
      expect(measureName(m.title ? `${m.name} ${m.title}` : m.name)).toBeLessThanOrEqual(textWidth(m.portrait !== null));
    }
  });

  it('a line too long for the box is caught', () => {
    expect(wrapFor('word '.repeat(80), true).length).toBeGreaterThan(DIALOGUE.maxLines);
  });
});
