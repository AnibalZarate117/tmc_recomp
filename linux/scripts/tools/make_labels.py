#!/usr/bin/env python3
"""
Genera el archivo de etiquetas para gba-recomp (formato "gba-labels v1") a partir
de tmc_functions.txt (salida de extract_symbols.py).

  uso: make_labels.py <tmc_functions.txt> <rom.gba> <salida.labels>

Formato de salida:
  gba-labels v1
  rom-sha256 <sha256 de la ROM>
  rom <dirección hex de 8 dígitos, sin 0x> <a|t>

Sustituye al antiguo bloque de awk, que usaba strtonum (solo existe en gawk; Debian,
Devuan y loc-OS traen mawk por defecto).
"""
import hashlib
import sys
from pathlib import Path

ROM_LO, ROM_HI = 0x08000000, 0x0E000000


def main() -> int:
    if len(sys.argv) != 4:
        print(__doc__, file=sys.stderr)
        return 2
    funcs, rom, out = (Path(a) for a in sys.argv[1:])

    sha = hashlib.sha256()
    with open(rom, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            sha.update(chunk)

    seen = set()
    lines = []
    for raw in funcs.read_text().splitlines():
        p = raw.split()
        if len(p) < 3:
            continue
        try:
            a = int(p[0], 16)
        except ValueError:
            continue
        a &= ~1
        if not (ROM_LO <= a < ROM_HI) or a in seen:
            continue
        seen.add(a)
        mode = "a" if p[2].lower() in ("a", "arm") else "t"
        lines.append(f"rom {a:08x} {mode}\n")

    with open(out, "w") as f:
        f.write("gba-labels v1\n")
        f.write(f"rom-sha256 {sha.hexdigest()}\n")
        f.writelines(lines)

    print(f"       Etiquetas generadas: {len(lines)} en {out}")
    return 0 if lines else 1


if __name__ == "__main__":
    sys.exit(main())
