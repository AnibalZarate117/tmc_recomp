#!/usr/bin/env python3
"""
Lee la salida de `arm-none-eabi-readelf -sW tmc.elf` por stdin y genera, en el
directorio indicado:

  tmc_functions.txt  ->  <addr> <size> <arm|thumb> <nombre>
  tmc.sym            ->  <addr> <nombre>            (formato estilo no$gba/mGBA)
  tmc_seed.toml      ->  extra_func = [ ... ]       (semilla de puntos de entrada)

Se usa readelf (no nm) porque conserva el bit 0 de st_value, que en ARM indica
Thumb. Asi sabemos el modo (ARM/Thumb) de cada funcion, dato clave para que el
recompilador estatico decodifique bien desde el primer byte.
"""
import sys
from pathlib import Path

ROM_LO, ROM_HI = 0x08000000, 0x0A000000   # ROM cacheada/espejo de waitstates 0

def main() -> int:
    if len(sys.argv) != 2:
        print("uso: extract_symbols.py <dir_salida>", file=sys.stderr)
        return 2
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)

    funcs = {}          # addr -> (size, mode, name)
    for line in sys.stdin:
        p = line.split()
        # Num: Value Size Type Bind Vis Ndx Name
        if len(p) < 8 or not p[0].endswith(":"):
            continue
        value, size, typ, ndx, name = p[1], p[2], p[3], p[6], p[7]
        if typ != "FUNC" or ndx == "UND" or name.startswith("$"):
            continue
        try:
            v = int(value, 16)
            sz = int(size, 0)
        except ValueError:
            continue
        addr, thumb = v & ~1, v & 1
        if not (ROM_LO <= addr < ROM_HI):
            continue
        funcs.setdefault(addr, (sz, "thumb" if thumb else "arm", name))

    if not funcs:
        print("ERROR: no se encontraron funciones FUNC en ROM (08xxxxxx).", file=sys.stderr)
        return 1

    items = sorted(funcs.items())
    n_thumb = sum(1 for _, (_, m, _) in items if m == "thumb")

    with open(out / "tmc_functions.txt", "w") as f:
        for addr, (sz, mode, name) in items:
            f.write(f"{addr:08x} {sz:x} {mode} {name}\n")

    with open(out / "tmc.sym", "w") as f:
        for addr, (_, _, name) in items:
            f.write(f"{addr:08x} {name}\n")

    with open(out / "tmc_seed.toml", "w") as f:
        f.write("# Generado desde tmc.elf. Direcciones Thumb con bit0=1 (convencion de interworking).\n")
        f.write("extra_func = [\n")
        for addr, (_, mode, _) in items:
            f.write(f"    0x{addr | (1 if mode == 'thumb' else 0):08X},\n")
        f.write("]\n")

    print(f"{len(items)} funciones ({n_thumb} Thumb, {len(items) - n_thumb} ARM)")
    if n_thumb == 0:
        print("AVISO: 0 funciones Thumb; revisa que readelf conserve el bit 0.", file=sys.stderr)
    return 0

if __name__ == "__main__":
    sys.exit(main())
