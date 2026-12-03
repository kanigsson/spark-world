"""Linux native timings. Each RSS sample is the peak of a fresh Ada process."""
import statistics
import subprocess


def measure(mode, n, repeats, *options):
    samples = []
    peaks = []
    for _ in range(5):
        result = subprocess.check_output(['bin/measure', mode, str(n), str(repeats), *options],
                                         text=True).splitlines()
        elapsed, checksum = result[0].split()
        samples.append(float(elapsed) / repeats)
        peaks.append(int(result[1].split()[1]))
    elapsed = statistics.median(samples)
    consumed = {'det': 3, 'circle': 3, 'distance': 3, 'intersects': 3, 'construct': 3,
                'orientation': 2}.get(mode, 0)
    rate = (n - consumed) / elapsed
    print(f'{mode:10s} {n:8d} {",".join(options) or "20-bit":8s} {elapsed*1000:10.3f}'
          f' {rate:13,.0f} {statistics.median(peaks):8,d} {checksum:>12s}')


print('operation     points grid        ms/run    points/sec  RSS KiB     checksum')
for grid in [(), ('full',)]:
    for mode in ['det', 'circle']:
        measure(mode, 100000, 5, *grid)
for n in [256, 4000, 32768]:
    for mode in ['build','closest'] + (['reference'] if n <= 4000 else []):
        measure(mode, n, 8 if n <= 4000 else 2)
for n in [4000, 32768]:
    for mode in ['hull'] + (['hull_ref'] if n == 4000 else []):
        measure(mode, n, 5)
for mode in ['mesh', 'mesh_ref']:
    measure(mode, 128, 2)
measure('mesh', 256, 2)

for mode in ['orientation','distance','intersects','construct','locate','area']:
    measure(mode, 100000, 5)
measure('triangulate', 1000, 1)
