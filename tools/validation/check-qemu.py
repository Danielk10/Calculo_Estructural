#!/usr/bin/env python3
"""Run the app's input writers, then solve with the Android binaries under qemu-user."""
import json
import math
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[2]
BUILD = Path(os.environ.get("CAE_BUILD_ROOT", "/tmp/cae-android-" + str(os.getuid()))).resolve()
CPP = ROOT / "app/src/main/cpp"
JAVA = ROOT / "app/src/main/java/com/diamon/civil/solids/engine"


def frame(load, dims):
    return dict(
        nodes=[dict(id=i+1, x=i/10, y=0, z=0) for i in range(21)],
        elements=[dict(id=i, type="B31", elset="bar", nodes=[i, i+1]) for i in range(1, 21)],
        materials=[dict(name="steel", youngModulus=200e9, poissonRatio=0, density=7850)],
        sections=[dict(elset="bar", type="BEAM", material="steel", params=dims)],
        constraints=[dict(nodeId=1, dofs=list(range(1, 7)), value=0)],
        loads=[dict(nodeId=21, fx=0, fy=0, fz=0) | load])


def values(path, header):
    chunks = path.read_text().split(header)
    if len(chunks) < 2:
        raise ValueError(f"{header} missing from {path}")
    rows = chunks[-1].splitlines()[1:]
    data = []
    for row in rows:
        if not row.strip():
            if data:
                break
            continue
        data.append([float(x.replace("D", "E")) for x in row.split()])
    if not data or not all(math.isfinite(v) for row in data for v in row):
        raise ValueError(f"Invalid results in {path}")
    return data


def check(name, value, expected, tolerance=1e-5):
    if not math.isclose(value, expected, rel_tol=tolerance, abs_tol=1e-12):
        raise ValueError(f"{name}: got {value}, expected {expected}")
    print(f"  {name} = {value:.10g}", flush=True)


def verify(abi, tmp):
    work = tmp / abi
    work.mkdir()
    prefix = BUILD / "prefix" / abi
    env = dict(os.environ, CAE_BUILD_ROOT=str(tmp / "scratch"),
               BIONIC_ROOT=str(BUILD / "bionic" / abi), RUNTIME_LIBS=str(prefix / "lib"),
               OMP_NUM_THREADS="1", OPENBLAS_NUM_THREADS="1")
    print(abi, flush=True)

    def android(binary, *args):
        command = ["bash", ROOT / "tools/ndk/run-android.sh", abi, prefix / "bin" / binary, *args]
        run = subprocess.run(command, cwd=work, env=env, text=True, stdout=subprocess.PIPE,
                             stderr=subprocess.STDOUT)
        if run.returncode or "*ERROR" in run.stdout:
            raise RuntimeError(run.stdout[-3000:])
        if binary == "ccx" and not any(s in run.stdout for s in ("Job finished", "Total CalculiX Time:")):
            raise RuntimeError(run.stdout[-1500:])

    # N and mm. With nu=0 the fully restrained end gives an exact uniaxial patch.
    (work / "box.geo").write_text('''SetFactory("OpenCASCADE");
Box(1) = {0,0,0,100,10,10};
Transfinite Curve {1:12} = 2;
Transfinite Surface "*";
Recombine Surface "*";
Transfinite Volume "*";
''')
    android("gmsh", "box.geo", "-3", "-format", "inp", "-o", "job_solid_raw.inp")
    subprocess.run(["java", "-cp", tmp, "Box"], cwd=work, check=True)
    android("ccx", "-i", "job_solid")
    subprocess.run(["java", "-cp", tmp, "Box", "verify"], cwd=work, check=True)
    dat = work / "job_solid.dat"
    disps = values(dat, "displacements (vx,vy,vz)")
    stresses = values(dat, "stresses (elem, integ.pnt")
    if len(disps) != 8 or len(stresses) != 8:
        raise ValueError("Incomplete C3D8 result")
    check("C3D8 |U| mm", max(math.hypot(*d[1:]) for d in disps), 1000*100/(100*200000))
    check("C3D8 Sxx MPa", sum(s[2] for s in stresses)/8, 1000/100)
    check("C3D8 transverse/shear MPa", max(abs(v) for s in stresses for v in s[3:]), 0)

    # SI units. The B31 mesh has a small shear/discretization contribution in bending.
    inertia = 0.1**4/12
    section = json.loads((ROOT / "app/src/main/assets/sections.json").read_text())
    heb = next(s for s in section if s["name"] == "HEB200")
    dims = json.loads(subprocess.check_output(["java", "-cp", tmp, "Box", str(heb["A"]),
                                               str(heb["Iz"])], cwd=work, text=True))
    for case, load, dof, expected, tolerance in [
        ("unloaded", {}, 2, 0, 0),
        ("heb_axial", {"fx": 10000}, 1, 10000*2/(200e9*0.00781), 1e-5),
        ("heb_moment", {"mz": 1000}, 2, 1000*2**2/(2*200e9*5696e-8), 1e-5),
        ("axial", {"fx": 10000}, 1, 10000*2/(200e9*0.01), 1e-5),
        ("bending", {"fy": -1000}, 2, -1000*2**3/(3*200e9*inertia), 0.003),
        ("moment", {"mz": 1000}, 2, 1000*2**2/(2*200e9*inertia), 1e-5),
    ]:
        model = frame(load, dims if case.startswith("heb_") else [0.1, 0.1])
        deck = subprocess.check_output([tmp / "export"], input=json.dumps(model), text=True)
        (work / f"{case}.inp").write_text(deck)
        android("ccx", "-i", case)
        tip, = (r for r in values(work / f"{case}.dat", "displacements (vx,vy,vz)") if r[0] == 21)
        check(f"B31 {case} m", tip[dof], expected, tolerance)


    # Plane stress patch with two equal edge forces and zero Poisson contraction.
    panel = dict(
        nodes=[dict(id=i+1, x=x, y=y, z=0) for i, (x, y) in enumerate([(0,0),(2,0),(2,.1),(0,.1)])],
        elements=[dict(id=1, type="CPS4", elset="wall", nodes=[1,2,3,4])],
        materials=[dict(name="steel", youngModulus=200e9, poissonRatio=0, density=7850)],
        sections=[dict(elset="wall", type="PLANE_STRESS", material="steel", params=[0.1])],
        constraints=[dict(nodeId=i, dofs=[1,2], value=0) for i in (1,4)],
        loads=[dict(nodeId=i, fx=5000, fy=0, fz=0) for i in (2,3)])
    deck = subprocess.check_output([tmp / "export"], input=json.dumps(panel), text=True)
    (work / "wall.inp").write_text(deck)
    android("ccx", "-i", "wall")
    wall = values(work / "wall.dat", "displacements (vx,vy,vz)")
    for i in (2, 3):
        node, = (r for r in wall if r[0] == i)
        check(f"CPS4 node {i} axial m", node[1], 10000*2/(200e9*0.01))


def main():
    with TemporaryDirectory(prefix="fea-check-") as folder:
        tmp = Path(folder)
        (tmp / "export.cpp").write_text('''#include "AnalysisModel.hpp"
#include <iostream>
#include <iterator>
int main() {
    FEA::AnalysisModel model;
    model.fromJson(std::string(std::istreambuf_iterator<char>(std::cin), {}));
    std::cout << model.toInpString();
}
''')
        (tmp / "Box.java").write_text('''import java.io.File;
import com.diamon.civil.solids.engine.SolidInpAssembler;
import com.diamon.civil.solids.engine.SolidResults;
import com.diamon.civil.structural.engine.BeamSection;
class Box {
    public static void main(String[] args) throws Exception {
        if (args.length == 2) {
            System.out.println(java.util.Arrays.toString(BeamSection.rectangleMetres(
                    Double.parseDouble(args[0]), Double.parseDouble(args[1]))));
            return;
        }
        if (args.length > 0) {
            SolidResults dat = SolidResults.read(new File("."));
            SolidResults frd = SolidResults.readFrd(new File("job_solid.frd"));
            if (dat.displacementCount != 8 || frd.displacementCount != 8 ||
                Math.abs(dat.displacements.get(0).mag - 0.005) > 1e-8 ||
                Math.abs(frd.displacements.get(0).mag - 0.005) > 1e-8 ||
                Math.abs(dat.stresses.get(0).vm - 10) > 1e-5) {
                throw new AssertionError("Unexpected solid report results");
            }
            return;
        }
        SolidInpAssembler.assemble(new File("."), "job_solid", "Test alloy", 200000, 0,
                1000, 1, "X_MIN", "X_MAX", "C3D8");
    }
}
''')
        subprocess.run(["g++", "-std=c++17", "-I", CPP / "include", CPP / "AnalysisModel.cpp",
                        tmp / "export.cpp", "-o", tmp / "export"], check=True)
        subprocess.run(["javac", "-d", tmp, JAVA / "SolidInpAssembler.java",
                        JAVA / "SolidResults.java", JAVA.parents[1] / "structural/engine/BeamSection.java",
                        tmp / "Box.java"], check=True)
        for abi in sys.argv[1:] or ["arm64-v8a", "armeabi-v7a", "x86", "x86_64"]:
            if abi not in {"arm64-v8a", "armeabi-v7a", "x86", "x86_64", "riscv64"}:
                raise ValueError(abi)
            verify(abi, tmp)


if __name__ == "__main__":
    main()
