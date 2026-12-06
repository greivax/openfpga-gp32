#!/usr/bin/env python3
"""Bit-reverse a Quartus .rbf bitstream into Analogue Pocket's .rbf_r format."""
import sys
from pathlib import Path

REV_TABLE = bytes(int(f"{b:08b}"[::-1], 2) for b in range(256))


def reverse_rbf(src: Path, dst: Path) -> None:
    data = src.read_bytes()
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_bytes(data.translate(REV_TABLE))
    print(f"Bit-reversed {src} ({len(data):,} bytes) -> {dst}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        print("Usage: reverse_rbf.py <input.rbf> <output.rbf_r>", file=sys.stderr)
        sys.exit(1)
    reverse_rbf(Path(sys.argv[1]), Path(sys.argv[2]))
