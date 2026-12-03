from pathlib import Path
import subprocess
import sys

CASES = {
    "df0": "0",
    "df9223372036854775808": "-0",
    "df1": "5e-324",
    "df9218868437227405311": "1.7976931348623157e308",
    "sf1": "1e-45",
    "sf2139095039": "3.4028235e38",
    "dp-.0e999999999999": "9223372036854775808",
    "dp4.9406564584124654e-324": "1",
    "sp3.4028236e38": "OVERFLOW",
    "dp1.e309": "OVERFLOW",
    "sp16777217": "1266679808",
    "dp1e": "INVALID",
    "dp+": "INVALID",
    "dp.e3": "INVALID",
    "dp 1": "INVALID",
    "sp1_0": "INVALID",
    "dp": "INVALID",
}
CASES.update({key[0] + key[1].upper() + key[2:]: value for key, value in CASES.items()})
CASES.update({key[0] + ("C" if key[1] == "f" else "c") + key[2:]: value
              for key, value in CASES.items() if key[1] in "fp"})
CASES.update({key[0] + "Z" + key[2:]: value for key, value in CASES.items() if key[1] == "f"})
exe = Path(__file__).resolve().parents[1] / (sys.argv[1] if len(sys.argv) > 1 else "bin/queries")
out = subprocess.run([exe], input="\n".join(CASES) + "\n", text=True,
                     capture_output=True, check=True).stdout.splitlines()
assert out == list(CASES.values()), list(zip(CASES.items(), out))
print(f"{len(CASES)} conversion cases passed")
