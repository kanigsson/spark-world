"""Cross-check literal input and images against Python's IP address types."""
from ipaddress import ip_address, IPv6Address
from random import Random
import subprocess

rng = Random(0)
cases = []
for _ in range(128):
    v4 = ip_address(rng.getrandbits(32))
    v6 = IPv6Address(rng.getrandbits(128))
    cases.extend([str(v4), str(v6), v6.exploded.upper(), f"::ffff:{v4}"])
    for n in range(9):
        words = v6.exploded.split(":")
        words[n:n+2] = ["0000"] * min(2, 8 - n)
        cases.append(str(IPv6Address(":".join(words))))
    cases.extend([f"0{v4}", str(v6) + ":", f"::{v4}::", str(v4) + ".1"])

run = subprocess.run(["obj/tests/fsf/address_probe"], text=True,
                     input="\n".join(cases) + "\n", capture_output=True,
                     check=True, timeout=10)
lines = run.stdout.splitlines()
assert len(lines) == len(cases)
for text, actual in zip(cases, lines):
    try:
        address = ip_address(text)
        expected = (address.packed.hex(":", 2) if address.version == 6
                    else str(address))
    except ValueError:
        expected = "invalid"
    assert actual == expected, (text, expected, actual)
print(f"Checked {len(cases)} IP address cases")
