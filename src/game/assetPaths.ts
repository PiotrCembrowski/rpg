/**
 * Resolve a path written relative to a folder inside assets/ (as heroes.json
 * does, e.g. "../../ui/title_bg.png" from "sprites/heroes") into a path
 * relative to assets/. Pure string maths, POSIX separators.
 */
export function resolveAssetPath(baseDir: string, relative: string): string {
  const parts = relative.startsWith('/') ? [] : baseDir.split('/').filter(Boolean);
  for (const seg of relative.split('/')) {
    if (seg === '' || seg === '.') continue;
    if (seg === '..') {
      if (parts.length === 0) throw new Error(`Asset path escapes assets/: ${baseDir} + ${relative}`);
      parts.pop();
    } else parts.push(seg);
  }
  return parts.join('/');
}
