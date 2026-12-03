"""Test the contract itself on proposed outputs, without calling either hull implementation."""
from itertools import product
import subprocess

from hulls import chain


def main():
    sites = [(0,0),(1,0),(2,0),(0,2)]
    lines = []
    for mask in range(1 << len(sites)):
        ps = [p for j,p in enumerate(sites) if mask >> j & 1]
        if ps:
            ps = [ps[-1], *ps]  # ensure both input order and multiplicity vary
        for upper in [False, True]:
            want = tuple(chain(sorted(set(ps), reverse=upper)))
            for length in range(5):
                for proposal in product(sites, repeat=length):
                    header = [len(ps),length,int(upper),int(proposal == want)]
                    lines.append(' '.join(map(str, header + [v for p in [*ps,*proposal] for v in p])))
    subprocess.run(['bin/checks/envelope_contracts'], input='\n'.join(lines)+'\n',
                   text=True, check=True)
    print(f'{len(lines)} proposed hull chains checked against the contract')


if __name__ == '__main__':
    main()
