"""Convert a raw binary image into an 8192-word $readmemh file."""

import pathlib
import sys

WORDS = 8192


def main() -> int:
    if len(sys.argv) != 3:
        print("usage: bin_to_hex.py <input.bin> <output.hex>", file=sys.stderr)
        return 1

    data = pathlib.Path(sys.argv[1]).read_bytes()
    if len(data) > WORDS * 4:
        print("image is larger than 32 KiB", file=sys.stderr)
        return 1

    data = data + bytes(WORDS * 4 - len(data))
    lines = []
    for index in range(WORDS):
        word = int.from_bytes(data[index * 4:(index + 1) * 4], "little")
        lines.append(f"{word:08x}")

    pathlib.Path(sys.argv[2]).write_text("\n".join(lines) + "\n", encoding="ascii")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
