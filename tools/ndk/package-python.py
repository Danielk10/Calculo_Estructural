"""Prepara Python 3.11 para el empaquetador de Android, sin ejecutables en assets."""
import sys
import os
import shutil
import subprocess
import struct
import re
import ast
import zipfile
from pathlib import Path
from tempfile import TemporaryDirectory

MACHINES = {"arm64-v8a": (2, 183), "armeabi-v7a": (1, 40), "x86_64": (2, 62),
            "x86": (1, 3), "riscv64": (2, 243)}
ROOT = Path(os.environ.get("CAE_BUILD_ROOT", "/tmp/cae-android-%d" % os.getuid()))
SDK = Path(os.environ.get("ANDROID_SDK_ROOT", "/tmp/android-sdk"))
NDK = Path(os.environ.get("ANDROID_NDK_HOME", SDK / "ndk/30.0.16248370"))
BIN = NDK / "toolchains/llvm/prebuilt/linux-x86_64/bin"
SYSTEM = {"libc.so", "libm.so", "libz.so", "liblog.so", "libdl.so"}


def check_elf(file, abi, expected, executable=False):
    with file.open("rb") as src:
        header = src.read(20)
    if (header[:4] != b"\x7fELF" or header[5] != 1 or
            (header[4], struct.unpack_from("<H", header, 18)[0]) != MACHINES[abi] or
            struct.unpack_from("<H", header, 16)[0] != 3):
        raise ValueError(f"{file} no es un ELF de {abi} apto para Android")
    report = subprocess.check_output([BIN / "llvm-readelf", "-ldW", file], text=True)
    loads = [int(line.split()[-1], 16) for line in report.splitlines()
             if line.strip().startswith("LOAD ")]
    if not loads or min(loads) < 16384:
        raise ValueError(f"Falta alineación a 16 KiB en {file}")
    if re.search(r"\((?:RPATH|RUNPATH|TEXTREL)\)", report):
        raise ValueError(f"{file} contiene rutas externas o reubicaciones de texto")
    if executable != ("INTERP" in report):
        raise ValueError(f"Tipo de binario equivocado en {file}")
    needs = set(re.findall(r"\(NEEDED\).*?\[(.*?)\]", report))
    unknown = needs - SYSTEM - expected
    if unknown:
        raise ValueError(f"{file} requiere {unknown}")
    if executable and "libpython3_11.so" not in needs:
        raise ValueError(f"Falta el enlace a Python en {file}")


def add_stdlib(dest):
    lib = ROOT / "src/python/Lib"
    if not (lib / "encodings/utf_8.py").is_file():
        raise FileNotFoundError("Falta el árbol de fuentes de CPython")
    skip = {"test", "tests", "idlelib", "turtledemo", "ensurepip", "tkinter", "__pycache__"}
    with zipfile.ZipFile(dest / "python311.zip", "w", zipfile.ZIP_DEFLATED) as out:
        for path in sorted(lib.rglob("*.py")):
            relative = path.relative_to(lib)
            if skip.intersection(relative.parts):
                continue
            info = zipfile.ZipInfo(relative.as_posix())
            out.writestr(info, path.read_bytes(), zipfile.ZIP_DEFLATED)


def stage(dest, abis):
    assets = dest / "assets/python"
    assets.mkdir(parents=True)
    add_stdlib(assets)
    for abi in abis:
        prefix = ROOT / "prefix" / abi
        native = dest / "jniLibs" / abi
        native.mkdir(parents=True)
        for source, name in (("bin/python3.11", "libpython_bin.so"),
                             ("lib/libpython3_11.so", "libpython3_11.so")):
            out = native / name
            subprocess.run([BIN / "llvm-strip", "--strip-unneeded", "-o", out,
                            prefix / source], check=True)
            out.chmod(0o755)
            check_elf(out, abi, {"libpython3_11.so"}, name == "libpython_bin.so")
        # La configuración de tamaño de puntero y plataforma es propia de cada ABI.
        config, = (prefix / "lib").glob("_sysconfigdata_*.py")
        data = ast.literal_eval(ast.parse(config.read_text()).body[0].value)
        for key, value in data.items():
            if isinstance(value, str):
                data[key] = value.replace(str(ROOT), "/usr").replace(str(NDK), "/ndk")
        with zipfile.ZipFile(assets / f"{abi}.zip", "w", zipfile.ZIP_DEFLATED) as out:
            out.writestr(zipfile.ZipInfo(config.name), "build_time_vars = " + repr(data),
                         zipfile.ZIP_DEFLATED)
        print(f"{abi} Python 3.11 OK")


def main():
    dest = Path(sys.argv[1]).absolute()
    abis = sys.argv[2:]
    if not abis or not set(abis) <= MACHINES.keys() or len(abis) != len(set(abis)):
        raise ValueError("Indica una o más ABI Android sin repetir")
    if dest.name != "runtime" or dest.is_symlink():
        raise ValueError("Se requiere un directorio generado llamado runtime")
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
