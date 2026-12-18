#!/bin/bash
cd /home/claude/ashford
for t in "0 0" "1 0" "0 1" "1 1"; do
  python3 worldmap2.py tile $t > out/tile_${t// /_}.log 2>&1
done
python3 worldmap2.py composite > out/composite.log 2>&1
echo done > out/tiles_done.flag
