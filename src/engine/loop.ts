/** requestAnimationFrame loop with a clamped delta (seconds). */
export function startLoop(tick: (dtSeconds: number) => void): () => void {
  let last = performance.now();
  let handle = 0;
  const frame = (now: number) => {
    const dt = Math.min(0.1, Math.max(0, (now - last) / 1000));
    last = now;
    tick(dt);
    handle = requestAnimationFrame(frame);
  };
  handle = requestAnimationFrame(frame);
  return () => cancelAnimationFrame(handle);
}
