# The Legend of Zelda: The Minish Cap — Recompilación Nativa (Linux y Windows)

Este proyecto contiene los scripts automatizados para extraer los símbolos de la descompilación oficial ([zeldaret/tmc](https://github.com/zeldaret/tmc)) y recompilar estáticamente *The Legend of Zelda: The Minish Cap* a código nativo usando [JRickey/gba-recomp](https://github.com/JRickey/gba-recomp).

---

## Estructura de carpetas

Para que las rutas relativas de los scripts funcionen correctamente, mantén la siguiente estructura:
En linux
```text
minishcaprecomp/                          <-- Carpeta raíz del proyecto
├── MinishCap.gba                    <-- ROM base (versión USA no incluida)
├── README.md                        <-- Readme
├── scripts/
│   ├── common.sh                    <-- Funciones compartidas (Linux)
│   ├── 00_setup_arch.sh             <-- Instalador de dependencias (Arch Linux)
│   ├── 01_build_linux.sh            <-- Extracción de símbolos y build nativo (Linux)
│   └── tools/
│       └── extract_symbols.py       <-- Extractor de funciones ARM/Thumb (Linux)
├── symbols/
│   └── tmc.labels                   <-- Mapa de funciones generado en Linux
└── gba-recomp/                      <-- Clonado y compilado automáticamente por los scripts
```
En windows
```text
tmc-recomp/                          <-- Carpeta raíz del proyecto
├── MinishCap.gba                    <-- ROM base (versión USA no incluida)
├── scripts/
│   ├── 00_setup_windows.bat         <-- Instalador de dependencias (Windows)
│   └── 01_build_windows.bat         <-- Build nativo (Windows)
├── symbols/
│   └── tmc.labels                   <-- Mapa de funciones generado en Linux (reutilizado en Windows)
└── gba-recomp/                      <-- Clonado y compilado automáticamente por los scripts
```

---

## 📋 Requisitos de la ROM

* **Archivo:** `MinishCap.gba` ubicado en la carpeta raíz del proyecto (`tmc-recomp/`).
* **Versión requerida:** **USA**. Es indispensable que sea la revisión USA para que las direcciones de memoria coincidan con `zeldaret/tmc`.

---

## 🐧 Uso en Arch Linux

El flujo en Linux realiza el proceso completo: instala herramientas, compila `zeldaret/tmc` para extraer los símbolos exactos de las funciones y compila la versión nativa (`MinishCap.so`).

### 1. Instalar dependencias (opcional, el script 01 lo hace automático)
Debe de mover la carpeta minishcaprecomp/ a la raiz, ejecutar 00_setup_arch.sh
```bash
cd minishcaprecomp/scripts
chmod +x *.sh
./00_setup_arch.sh
```
Este instala las herramientas necesarias para la compilacion.

### 2. Extraer símbolos y compilar el juego
```bash
./01_build_linux.sh
```
Este proceso:
1. Verifica el `SHA-1` de `MinishCap.gba`.
2. Compila `agbcc` y `zeldaret/tmc` para generar `tmc.elf`.
3. Extrae las funciones ARM/Thumb y crea `symbols/tmc.labels`.
4. Clona y compila `gba-recomp`.
5. Genera la librería nativa `gba-recomp/out/MinishCap.so`.

### 3. Ejecutar el juego en Linux
```bash
../gba-recomp/target/release/recomp play ../MinishCap.gba --stats
```

---

## 🪟 Uso en Windows

En Windows **no necesitas volver a compilar la descompilación ni extraer símbolos**. Solo necesitas copiar el archivo `symbols/tmc.labels` generado en Linux junto con tu `MinishCap.gba`.

### 1. Preparar archivos
Asegúrate de tener en tu carpeta `tmc-recomp\`:
* `MinishCap.gba` en la raíz.
* `symbols\tmc.labels` dentro de la carpeta `symbols\`.

### 2. Instalar dependencias y compilar
Abre **PowerShell** o **CMD** dentro de `tmc-recomp\scripts\` y ejecuta:
```powershell
.\01_build_windows.bat
```
*(Si falta alguna herramienta, `01_build_windows.bat` ejecutará automáticamente `00_setup_windows.bat` para instalar **Git**, **Visual Studio 2022 Build Tools**, **Rust** y **Zig** mediante `winget`, además de configurar el wrapper `cc.cmd`).*

> **Nota:** Si es la primera vez que instalas Visual Studio Build Tools, aceptará la descarga de unos gigas; espera a que termine antes de continuar.

### 3. Ejecutar el juego en Windows
Una vez finalizado el proceso (cuando genere `gba-recomp\out\MinishCap.dll`), inicia el juego desde PowerShell:
```powershell
..\gba-recomp\target\release\recomp.exe play ..\MinishCap.gba --stats
```

#### Crear acceso directo rápido (`jugar.bat`)
Puedes crear un archivo `jugar.bat` en la carpeta raíz (`tmc-recomp\`) con el siguiente contenido para abrir el juego con doble clic:
```bat
@echo off
start "" "%~dp0gba-recomp\target\release\recomp.exe" play "%~dp0MinishCap.gba"
```

---

