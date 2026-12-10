#!/usr/bin/env python3
"""
Comprueba que las funciones conocidas de zeldaret/tmc (tmc_functions.txt)
aparecen en el codigo C/C++ generado por el recompilador.

Busca cada direccion (8 digitos hex, con y sin bit Thumb) entre los
identificadores/literales del codigo generado. Es una heuristica: funciona si
el recompilador conserva la direccion en el nombre ("func_08000a00") o en una
tabla de despacho.

uso: verify_symbols.py <tmc_functions.txt> <dir_codigo_generado> [umbral=0.90]
Escribe missing_functions.txt junto al archivo de simbolos.
Codigo de salida: 0 = cobertura >= umbral, 3 = por debajo.
"""
import re
import sys
from pathlib import Path

TOKEN = re.compile(r"(?<![0-9a-f])0[89][0-9a-f]{6}(?![0-9a-f])")
EXTS = {".c", ".h", ".cc", ".cpp", ".hpp", ".inc"}

def main() -> int:
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    sym_file, src_dir = Path(sys.argv[1]), Path(sys.argv[2])
    threshold = float(sys.argv[3]) if len(sys.argv) > 3 else 0.90

    funcs = []
    for line in sym_file.read_text().splitlines():
        p = line.split()
        if len(p) >= 4:
            funcs.append((int(p[0], 16), p[3]))

    seen = set()
    nfiles = 0
    for path in src_dir.rglob("*"):
        if path.suffix.lower() in EXTS and "build-linux" not in path.parts:
            nfiles += 1
            seen.update(int(t, 16) for t in TOKEN.findall(path.read_text(errors="ignore").lower()))

    if nfiles == 0:
        print(f"ERROR: no hay archivos C/C++ en {src_dir}", file=sys.stderr)
        return 1

    missing = [(a, n) for a, n in funcs if a not in seen and (a | 1) not in seen]
    found = len(funcs) - len(missing)
    ratio = found / len(funcs) if funcs else 0.0

    (sym_file.parent / "missing_functions.txt").write_text(
        "".join(f"{a:08x} {n}\n" for a, n in missing)
    )
    print(f"Cobertura de simbolos: {found}/{len(funcs)} ({ratio:.1%}) en {nfiles} archivos")
    if missing:
        print(f"Faltan {len(missing)} -> {sym_file.parent / 'missing_functions.txt'}")
        print("  (primeras 5: " + ", ".join(n for _, n in missing[:5]) + ")")
    return 0 if ratio >= threshold else 3

if __name__ == "__main__":
    sys.exit(main())
