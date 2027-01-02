#!/usr/bin/env python3
"""Empaqueta CalculiX 2.24 (ccx MT) + Gmsh 5.0.0 + Open CASCADE 8.0.2 completo
(DRAWEXE -b headless sin Tk/X11, TKDEGLTF/TKXSDRAWGLTF, TKIVtk/TKIVtkDraw,
FreeType, FreeImage, Draco, RapidJSON, oneTBB, GLES2/EGL) + VTK 9.7.2 completo
(GLES/EGL sin X11, con proj.db) + Tcl 8.6.19 para Calculo_Estructural (5 ABI).

Cumple estrictamente:
- Cero ejecutables o .so en assets/ (todo en jniLibs/<abi>/lib*.so para W^X Android 10-16+).
- Auditoría ELF completa por ABI: e_machine exacto, alineación PT_LOAD >= 16 KiB en
  todos los ELF compilados, SONAME/NEEDED sin versión, sin RPATH/RUNPATH/TEXTREL,
  sin libomp/_ZGV/libtk/libX11, grafo de dependencias 100 % cerrado dentro de
  jniLibs/<abi>/ + bibliotecas estándar del sistema Android.
"""
import os
import re
import shutil
import struct
import subprocess
import sys
import zipfile
from pathlib import Path
from tempfile import TemporaryDirectory

MACHINES = {
    "arm64-v8a": (2, 183),
    "armeabi-v7a": (1, 40),
    "x86_64": (2, 62),
    "x86": (1, 3),
    "riscv64": (2, 243),
}
ROOT = Path(os.environ.get("CAE_BUILD_ROOT", "/tmp/cae-android"))
SDK = Path(os.environ.get("ANDROID_SDK_ROOT", "/tmp/android-sdk"))
NDK = Path(os.environ.get("ANDROID_NDK_HOME", SDK / "ndk/30.0.16248370"))
BIN = NDK / "toolchains/llvm/prebuilt/linux-x86_64/bin"
SYSTEM_LIBS = {
    "libc.so", "libm.so", "libz.so", "liblog.so", "libdl.so", "libandroid.so",
    "libEGL.so", "libGLESv2.so", "libGLESv3.so",
}

# Bibliotecas de otros motores/pilas que pueden convivir en $prefix/<abi>/lib
# pero que CalculiX + Gmsh + OCCT + VTK no usan ni deben empaquetar.
EXCLUDED_PREFIXES = (
    "libpython",
    "libpyext",
    "libffi",
    "libopensees",
    "libtfel",
    "libmfront",
    "libmtest",
    "libmfm",
    "libmgis",
    "libaster",
    "libbib",
    "libmumps",
    "libdmumps",
    "libsmumps",
    "libcmumps",
    "libzmumps",
    "libscotch",
    "libesmumps",
    "libmetis",
    "libpord",
    "libarpack",
    "libspooles",
    "libtk8",
    "libx11",
    "libxcb",
    "libxft",
    "libfontconfig",
)


def is_elf(path: Path) -> bool:
    try:
        with path.open("rb") as f:
            return f.read(4) == b"\x7fELF"
    except OSError:
        return False


def strip_copy(src: Path, dst: Path, executable: bool = False, strip: bool = True):
    if strip:
        subprocess.run(
            [str(BIN / "llvm-strip"), "--strip-unneeded", "-o", str(dst), str(src)],
            check=True,
        )
    else:
        shutil.copy2(src, dst)
    dst.chmod(0o755 if executable else 0o644)


def check_elf(file: Path, abi: str, available_libs: set, executable: bool = False):
    with file.open("rb") as f:
        header = f.read(20)
    if (
        header[:4] != b"\x7fELF"
        or header[5] != 1
        or (header[4], struct.unpack_from("<H", header, 18)[0]) != MACHINES[abi]
        or struct.unpack_from("<H", header, 16)[0] != 3
    ):
        raise ValueError(f"{file} no es un ELF PIE/DSO válido de {abi}")

    report = subprocess.check_output([str(BIN / "llvm-readelf"), "-ldW", str(file)], text=True)
    loads = [
        int(line.split()[-1], 16)
        for line in report.splitlines()
        if line.strip().startswith("LOAD ")
    ]
    if not loads:
        raise ValueError(f"Sin segmentos LOAD en {file}")
    allow_4k = file.name == "libc++_shared.so" and abi in {"armeabi-v7a", "x86", "riscv64"}
    if not allow_4k and min(loads) < 16384:
        raise ValueError(f"Falta alineación 16 KiB ({hex(min(loads))}) en {file}")

    if re.search(r"\((?:RPATH|RUNPATH|TEXTREL)\)", report):
        raise ValueError(f"{file} contiene RPATH, RUNPATH o TEXTREL")
    if executable != ("INTERP" in report):
        raise ValueError(f"Tipo ejecutable/librería inesperado en {file}")

    soname_m = re.search(r"Library soname:\s*\[(.*?)\]", report)
    if soname_m and re.search(r"\.so\.[0-9]", soname_m.group(1)):
        raise ValueError(f"SONAME versionado ({soname_m.group(1)}) en {file}")

    needs = set(re.findall(r"\(NEEDED\).*?\[(.*?)\]", report))
    for dep in needs:
        if re.search(r"\.so\.[0-9]", dep) or dep in {
            "libomp.so",
            "libstdc++.so",
            "libgcc_s.so",
            "libc.so.6",
            "libtk8.6.so",
            "libX11.so",
            "libxcb.so",
            "libXft.so",
            "libfontconfig.so",
        }:
            raise ValueError(f"Dependencia prohibida {dep} en {file}")
    missing = needs - SYSTEM_LIBS - available_libs
    if missing:
        raise ValueError(f"{file} requiere bibliotecas ausentes en jniLibs/{abi}: {sorted(missing)}")

    nm_out = subprocess.check_output(
        [str(BIN / "llvm-nm"), "-D", "--undefined-only", str(file)],
        text=True,
        stderr=subprocess.DEVNULL,
    )
    if re.search(r"\bU _ZGV", nm_out):
        raise ValueError(f"{file} referencia símbolos glibc libmvec (_ZGV*)")


def find_draw_resources(prefix: Path) -> Path | None:
    for cand in (
        prefix / "share/opencascade/resources/DrawResources",
        prefix / "share/opencascade/src/DrawResources",
        prefix / "src/DrawResources",
    ):
        if (cand / "DrawPlugin").is_file():
            return cand
    return None


def add_runtime_data(dest_assets: Path, ref_abi: str):
    """Empaqueta Tcl 8.6 (init.tcl), OCCT DrawResources (DrawPlugin/DrawDefault)
    y VTK libproj (proj.db) en runtime_data.zip con 0 ELFs."""
    prefix = ROOT / "prefix" / ref_abi
    tcl_dir = prefix / "lib/tcl8.6"
    if not (tcl_dir / "init.tcl").is_file():
        raise FileNotFoundError(f"Falta {tcl_dir / 'init.tcl'}")
    draw_res = find_draw_resources(prefix)
    if draw_res is None:
        raise FileNotFoundError(f"Falta DrawPlugin de OCCT en {prefix}")

    with zipfile.ZipFile(dest_assets / "runtime_data.zip", "w", zipfile.ZIP_DEFLATED, compresslevel=6) as out:
        # 1. Tcl 8.6 scripts (sin ELF ni tzdata/msgs)
        for path in sorted(tcl_dir.rglob("*")):
            if path.is_symlink() or not path.is_file() or is_elf(path):
                continue
            rel = path.relative_to(tcl_dir)
            if "tzdata" in rel.parts or "msgs" in rel.parts:
                continue
            out.write(path, arcname=f"lib/tcl8.6/{rel.as_posix()}")

        # 2. OCCT DrawResources (DrawPlugin, DrawDefault, Standard.tcl, etc.)
        for path in sorted(draw_res.rglob("*")):
            if path.is_symlink() or not path.is_file() or is_elf(path):
                continue
            rel = path.relative_to(draw_res)
            out.write(path, arcname=f"share/opencascade/resources/DrawResources/{rel.as_posix()}")

        # 3. VTK libproj data (proj.db portable)
        vtk_proj = prefix / "share/vtk-9.7/proj"
        if vtk_proj.is_dir():
            for path in sorted(vtk_proj.rglob("*")):
                if path.is_symlink() or not path.is_file() or is_elf(path):
                    continue
                rel = path.relative_to(vtk_proj)
                out.write(path, arcname=f"share/vtk-9.7/proj/{rel.as_posix()}")


def stage_abi(dest: Path, abi: str):
    prefix = ROOT / "prefix" / abi
    native = dest / "jniLibs" / abi
    native.mkdir(parents=True)

    # 1. Ejecutables -> lib*_bin.so
    exec_map = [
        (prefix / "bin/ccx", "libccx_bin.so"),
        (prefix / "bin/gmsh", "libgmsh_bin.so"),
        (prefix / "bin/DRAWEXE", "libDRAWEXE_bin.so"),
        (prefix / "bin/tclsh8.6", "libtclsh_bin.so"),
    ]
    executables = set()
    for src, name in exec_map:
        if not src.is_file():
            raise FileNotFoundError(f"Falta ejecutable {src} en {abi}")
        strip_copy(src, native / name, executable=True, strip=True)
        executables.add(name)

    # 2. Bibliotecas compartidas de CalculiX + Gmsh + OCCT completo + VTK completo
    for path in sorted((prefix / "lib").iterdir()):
        if path.is_symlink() or not path.is_file() or path.suffix != ".so":
            continue
        low = path.name.lower()
        if "opensees" in low or low.startswith(EXCLUDED_PREFIXES):
            continue
        if not is_elf(path):
            continue
        dst = native / path.name
        if dst.exists():
            continue
        strip_copy(path, dst, executable=False, strip=(path.name != "libc++_shared.so"))

    # Verificar que OCCT completo + GLTF + VTK están presentes
    for req in (
        "libTKernel.so", "libTKDraw.so", "libTKDEGLTF.so", "libTKXSDRAWGLTF.so",
        "libTKIVtk.so", "libTKIVtkDraw.so", "libfreetype.so", "libfreeimage.so",
        "libdraco.so", "libtbb.so", "libgmsh.so", "libopenblas.so",
        "libgfortran.so", "libgomp.so", "libtcl8.6.so",
        "libvtkCommonCore-9.7.so", "libvtkRenderingOpenGL2-9.7.so",
    ):
        if not (native / req).is_file():
            raise FileNotFoundError(f"Falta biblioteca obligatoria {req} en {abi}")

    # 3. Auditoría ELF completa con grafo cerrado de dependencias
    all_files = sorted(native.iterdir())
    available = {f.name for f in all_files}
    for f in all_files:
        check_elf(f, abi, available, executable=(f.name in executables))

    vtk_count = sum(1 for f in all_files if f.name.startswith("libvtk"))
    total_mb = sum(f.stat().st_size for f in all_files) / (1024 * 1024)
    print(f"{abi}: {len(all_files)} ELF verificados ({vtk_count} VTK, {total_mb:.1f} MiB sin comprimir) OK")


def stage(dest: Path, abis: list[str]):
    assets = dest / "assets/calculix"
    assets.mkdir(parents=True)
    add_runtime_data(assets, abis[0])
    for abi in abis:
        stage_abi(dest, abi)
    for p in assets.rglob("*"):
        if p.is_file() and is_elf(p):
            raise ValueError(f"ELF prohibido en assets/: {p}")
    assets_mb = sum(f.stat().st_size for f in assets.iterdir()) / (1024 * 1024)
    print(f"assets/calculix: {assets_mb:.1f} MiB (0 ELF) OK")


def main():
    if len(sys.argv) < 3:
        raise SystemExit("Uso: package-calculix.py <dest/runtime> <abi> [abi...]")
    dest = Path(sys.argv[1]).absolute()
    abis = sys.argv[2:]
    if not abis or not set(abis) <= MACHINES.keys() or len(abis) != len(set(abis)):
        raise ValueError("Indica una o más ABI Android válidas sin repetir")
    if dest.name != "runtime" or dest.is_symlink():
        raise ValueError("El directorio de salida debe llamarse runtime")
    dest.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=dest.parent) as temp:
        new = Path(temp) / "runtime"
        stage(new, abis)
        if dest.exists():
            if not (dest / ".generated").is_file():
                raise ValueError(f"{dest} no fue generado por esta herramienta")
            shutil.rmtree(dest)
        (new / ".generated").touch()
        new.rename(dest)


if __name__ == "__main__":
    main()
