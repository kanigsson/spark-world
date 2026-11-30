#!/usr/bin/env python3
"""Summarize run.py CSV as geometric means of per-corpus time ratios."""
import csv
import math
from collections import defaultdict
import sys

rows = defaultdict(dict)
for row in csv.DictReader(open(sys.argv[1])):
    rows[int(row['size']), row['file']][row['op']] = float(row['seconds'])
print('| Size | Files | Classical encode | Bijective encode | Classical decode | Bijective decode |')
print('| --- | ---: | ---: | ---: | ---: | ---: |')
for size in sorted({size for size, _ in rows}):
    ratios = [[], [], [], []]
    for (n, name), r in rows.items():
        if n != size:
            continue
        ratios[0].append(r['ce'] / min(r.get('bz', math.inf), r['saisss']))
        ratios[1].append(r['be'] / r['bbwt'])
        ratios[2].append(r['cd'] / r['unbwt'])
        ratios[3].append(r['bd'] / r['unbbwt'])
    means = [math.exp(sum(map(math.log, rs)) / len(rs)) for rs in ratios]
    print(f'| {size // 1048576} MiB | {len(ratios[0])} | ' + ' | '.join(f'{v:.2f}×' for v in means) + ' |')
