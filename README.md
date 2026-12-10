# The Legend of Zelda: The Minish Cap — Recompilación Nativa (Linux y Windows)

Este proyecto contiene scripts automatizados para extraer los símbolos del juego The Legend of Zelda The minish cap y recompilar estáticamente a código nativo usando el proyecto de [JRickey/gba-recomp](https://github.com/JRickey/gba-recomp).

---

## Estructura de carpetas

En linux
```text
tmc_recomp/linux/                    <-- Carpeta raíz del proyecto en Linux
├── MinishCap.gba                    <-- ROM base (versión USA no incluida)
├── scripts/
│   ├── common.sh                    <-- Funciones compartidas (Linux)
│   ├── 00_setup_linux.sh            <-- Instalador de dependencias (Debian/Devuan/loc-OS/Ubuntu y Arch)
│   ├── 01_build_linux.sh            <-- Extracción de símbolos y build nativo (Linux)
│   ├── 02_jugar.sh                  <-- Abre el juego ya compilado
│   └── tools/
│       ├── extract_symbols.py       <-- Extractor de funciones ARM/Thumb (Linux)
│       ├── make_labels.py           <-- Genera symbols/tmc.labels para gba-recomp
│       └── verify_symbols.py        <-- Comprobación opcional de cobertura de símbolos
├── symbols/                         <-- Generado por 01_build_linux.sh, tiene tmc.labels y demás símbolos
├── zeldaret_tmc/ y agbcc/           <-|-- Repositorios clonados y compilados automáticamente
└── gba-recomp/                      <-|
En windows
```text
tmc_recomp/windows/                  <-- Carpeta raíz del proyecto en Windows
├── MinishCap.gba                    <-- ROM base (versión USA no incluida)
├── scripts/
│   ├── 00_setup_windows.bat         <-- Instalador de dependencias (Windows)
│   └── 01_build_windows.bat         <-- Build nativo (Windows)
├── symbols/
│   └── tmc.labels                   <-- Mapa de funciones generado en Linux (reutilizado en Windows)
└── gba-recomp/                      <-- Clonado y compilado automáticamente por los scripts
```

---

## Requisitos de la ROM
* Archivo: `MinishCap.gba` ubicado en la carpeta raíz de cada plataforma (`tmc_recomp/linux/` o `tmc_recomp/windows/`).
* Versión requerida: USA. Es indispensable que sea la revisión USA para que las direcciones de memoria coincidan con `zeldaret/tmc`.
NOTA: La ROM del juego no viene incluida en el repositorio, deberas suministrar tu propia rom del juego. 

---

## Uso en Linux

Distribuciones soportadas:

| Familia | Ejemplos                                                          | Gestor |
|---------|-------------------------------------------------------------------|--------|
| Debian  | Debian 11/12/13, Devuan 4/5/6, **loc-OS**, Ubuntu, Linux Mint, MX | `apt`  |
| Arch    | Arch, Manjaro, EndeavourOS                                        |`pacman`|

El flujo en Linux realiza el proceso completo: instala herramientas, compila `zeldaret/tmc` para extraer los símbolos exactos de las funciones y compila la versión nativa (`MinishCap.so`).

Requisitos previos: conexión a internet, unos **6 GB libres** (compiladores de Rust y ARM más archivos intermedios)

> **Importante:** la ruta de la carpeta del proyecto **no debe tener espacios** (p. ej. usa `~/tmc_recomp`

### 1. Instalar dependencias (opcional, el script 01 lo hace automático)
Copia la carpeta `tmc_recomp/` (o solo `tmc_recomp/linux/`) a tu carpeta personal y ejecuta:
```bash
cd ~/tmc_recomp/linux/scripts
chmod +x *.sh tools/*.py
./00_setup_linux.sh
```
Este script:
* Detecta el gestor de paquetes (`apt` o `pacman`) e instala compiladores, `cmake`, la toolchain `arm-none-eabi` y las bibliotecas de audio/ventana (ALSA, udev, X11, xkbcommon).
* Instala **Rust** con `rustup` en `~/.cargo` si no hay uno ≥ 1.85 (Debian 11 trae 1.48 y Debian 12 trae 1.63, que no sirven). No necesita root.
* Clona `zeldaret/tmc` y compila `agbcc`.

### 2. Extraer símbolos y compilar el juego
Copia tu ROM como `tmc_recomp/linux/MinishCap.gba` y ejecuta:
```bash
./01_build_linux.sh
```
Este proceso:
1. Verifica el `SHA-1` de `MinishCap.gba`.
2. Compila `agbcc` y `zeldaret/tmc` para generar `tmc.elf`.
3. Extrae las funciones ARM/Thumb y crea `symbols/tmc.labels`.
4. Clona y compila `gba-recomp` (solo el binario `recomp`).
5. Genera la librería nativa `gba-recomp/out/MinishCap.so`.

Los repositorios externos se descargan en versiones fijas ya probadas (ver `scripts/common.sh`), para que una actualización de ellos no rompa la compilación. Si quieres la última versión: `GBA_RECOMP_REV=main ./01_build_linux.sh`.

La compilación del C generado usa mucha RAM por proceso; el script calcula cuántos procesos usar según la memoria libre (≈1 por cada 3 GB). Para forzarlo: `RECOMP_JOBS=4 ./01_build_linux.sh`.

### 3. Ejecutar el juego en Linux
```bash
./02_jugar.sh            # o con estadísticas: ./02_jugar.sh --stats
```

### Problemas comunes
* **`sh 01_build_linux.sh` da errores raros:** no pasa nada, el script se relanza solo con `bash`; aun así lo recomendado es `./01_build_linux.sh`.
* **`cargo: command not found` al usarlo a mano:** ejecuta `source ~/.cargo/env` (o abre una terminal nueva). Los scripts lo cargan solos.
* **Sin sonido:** el juego sigue funcionando en silencio si no encuentra dispositivo ALSA/PulseAudio/PipeWire.

---

## Uso en Windows

En Windows no necesitas volver a compilar la descompilación ni extraer símbolos. Solo necesitas copiar el archivo `symbols/tmc.labels` generado en Linux junto con tu `MinishCap.gba`.

### 1. Preparar archivos
Asegúrate de tener en tu carpeta `tmc_recomp\windows\`:
* `MinishCap.gba` en la raíz.
* `symbols\tmc.labels` dentro de la carpeta `symbols\`.

### 2. Instalar dependencias y compilar
Abre **PowerShell** o **CMD** dentro de `tmc_recomp\windows\scripts\` y ejecuta:
```powershell
.\01_build_windows.bat
```
*(Si falta alguna herramienta, `01_build_windows.bat` ejecutará automáticamente `00_setup_windows.bat` para instalar Git, Visual Studio 2022 Build Tools, Rust y  Zigmediante `winget`.*

### 3. Ejecutar el juego en Windows
Una vez finalizado el proceso (cuando genere `gba-recomp\out\MinishCap.dll`), inicia el juego desde PowerShell:
```powershell
..\gba-recomp\target\release\recomp.exe play ..\MinishCap.gba --stats
```
---