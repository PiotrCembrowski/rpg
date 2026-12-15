"""Compare a game capture with a reference image.
usage: python compare_capture.py capture.png reference.png [--tol 24] [--out diff.png]
Prints the share of pixels whose max channel difference is above --tol and writes a red heat map of the differences.
Dithered effects (glows, fog flicker, dust) differ frame to frame: judge the heat map, not only the number."""
import sys, argparse
import numpy as np
from PIL import Image
ap = argparse.ArgumentParser(); ap.add_argument('capture'); ap.add_argument('reference'); ap.add_argument('--tol', type=int, default=24); ap.add_argument('--out', default='diff.png')
a = ap.parse_args()
A = np.asarray(Image.open(a.capture).convert('RGB')).astype(int); B = np.asarray(Image.open(a.reference).convert('RGB')).astype(int)
if A.shape != B.shape: sys.exit(f'size differs: capture {A.shape[1]}x{A.shape[0]}, reference {B.shape[1]}x{B.shape[0]}')
d = np.abs(A - B).max(-1); bad = d > a.tol
print(f'{bad.mean() * 100:.2f}% of pixels differ by more than {a.tol}')
heat = (B * 0.35).astype(np.uint8); heat[bad] = (255, 40, 40)
Image.fromarray(heat).save(a.out); print('heat map:', a.out)
