/**
 * Sound effects and music by id: assets/audio/<id>.ogg (or .mp3 / .wav).
 * A missing file is a no-op, logged once per id, so scripts can name sounds
 * before they exist.
 */
const AUDIO_URLS: Record<string, string> = Object.fromEntries(
  Object.entries(
    import.meta.glob<string>('../../../assets/audio/**/*.{ogg,mp3,wav}', { eager: true, query: '?url', import: 'default' }),
  ).map(([path, url]) => [/([^/]+)\.(ogg|mp3|wav)$/.exec(path)![1]!, url]),
);

export function hasAudio(id: string): boolean {
  return id in AUDIO_URLS;
}

/** Plays sounds; works without any audio files (and without an Audio API, in tests). */
export class AudioService {
  private readonly missing = new Set<string>();
  private readonly loops = new Map<string, HTMLAudioElement>();
  private music: { id: string; el: HTMLAudioElement } | null = null;
  private fades = new Set<number>();

  constructor(private readonly urls: Readonly<Record<string, string>> = AUDIO_URLS) {}

  /** Ids asked for that have no file (for tests and debugging). */
  get missingIds(): string[] {
    return [...this.missing];
  }

  private url(id: string): string | null {
    const url = this.urls[id];
    if (url && typeof Audio !== 'undefined') return url;
    if (!this.missing.has(id)) {
      this.missing.add(id);
      if (!url) console.info(`Audio "${id}" not found in assets/audio/; playing silence.`);
    }
    return null;
  }

  /** Play a sound once, or loop it until `stopLoops`. */
  sfx(id: string, opts: { loop?: boolean } = {}): void {
    const url = this.url(id);
    if (!url) return;
    if (opts.loop) {
      if (this.loops.has(id)) return;
      const a = new Audio(url);
      a.loop = true;
      this.loops.set(id, a);
      void a.play().catch(() => undefined);
      return;
    }
    void new Audio(url).play().catch(() => undefined);
  }

  stopLoops(): void {
    for (const a of this.loops.values()) a.pause();
    this.loops.clear();
  }

  /** Crossfade to a music track over `fade` seconds (same track: nothing). */
  playMusic(id: string, fade = 0): void {
    if (this.music?.id === id) return;
    const url = this.url(id);
    const old = this.music;
    this.music = null;
    if (old) this.ramp(old.el, old.el.volume, 0, fade, () => old.el.pause());
    if (!url) return;
    const el = new Audio(url);
    el.loop = true;
    el.volume = fade > 0 ? 0 : 1;
    this.music = { id, el };
    void el.play().catch(() => undefined);
    if (fade > 0) this.ramp(el, 0, 1, fade);
  }

  stopMusic(fade = 0): void {
    const old = this.music;
    this.music = null;
    if (old) this.ramp(old.el, old.el.volume, 0, fade, () => old.el.pause());
  }

  stopAll(): void {
    this.stopLoops();
    this.stopMusic();
  }

  private ramp(el: HTMLAudioElement, from: number, to: number, seconds: number, done?: () => void): void {
    if (seconds <= 0) {
      el.volume = to;
      done?.();
      return;
    }
    const start = performance.now();
    const id = window.setInterval(() => {
      const k = Math.min(1, (performance.now() - start) / (seconds * 1000));
      el.volume = from + (to - from) * k;
      if (k >= 1) {
        window.clearInterval(id);
        this.fades.delete(id);
        done?.();
      }
    }, 50);
    this.fades.add(id);
  }
}
