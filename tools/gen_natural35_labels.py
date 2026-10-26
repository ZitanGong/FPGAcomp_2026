"""Pack the unchanged 35 frequency labels into a synchronous 2048 x 7 ROM."""
from pathlib import Path
import argparse

ROOT = Path(__file__).resolve().parents[1]
FREQ = (65, 73, 82, 87, 98, 110, 123, 131, 147, 165, 175, 196,
        220, 247, 262, 294, 330, 349, 392, 440, 494, 523, 587, 659,
        698, 784, 880, 988, 1047, 1175, 1319, 1397, 1568, 1760, 1976)
FONT = (
    ("01110", "10001", "10011", "10101", "11001", "10001", "01110"),
    ("00100", "01100", "00100", "00100", "00100", "00100", "01110"),
    ("01110", "10001", "00001", "00010", "00100", "01000", "11111"),
    ("11110", "00001", "00001", "01110", "00001", "00001", "11110"),
    ("00010", "00110", "01010", "10010", "11111", "00010", "00010"),
    ("11111", "10000", "10000", "11110", "00001", "00001", "11110"),
    ("01110", "10000", "10000", "11110", "10001", "10001", "01110"),
    ("11111", "00001", "00010", "00100", "01000", "01000", "01000"),
    ("01110", "10001", "10001", "01110", "10001", "10001", "01110"),
    ("01110", "10001", "10001", "01111", "00001", "00001", "01110"),
)


def packed():
    values = [0] * 2048
    for col, freq in enumerate(FREQ):
        for digit, char in enumerate(f"{freq:04d}"):
            for row, bits in enumerate(FONT[int(char)]):
                for bit, on in enumerate(bits):
                    if on == "1":
                        values[47 + col * 34 + digit * 6 + bit] |= 1 << row
    return "".join(f"{v:02x}\n" for v in values)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    path = ROOT / "rom/natural35_labels.hex"
    data = packed()
    if args.check:
        assert path.read_text(encoding="ascii") == data, "label ROM is stale"
    else:
        path.write_text(data, encoding="ascii")
    print("PASS natural35 label ROM: 2048 words x 7 bits")
