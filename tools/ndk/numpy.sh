#!/usr/bin/env bash
# NumPy 1.26.4 compilado en modo cruzado con Meson + OpenBLAS para CPython 3.11 Android.
source "$(dirname "$0")/android.sh" "$@"
for dep in "$prefix/lib/libopenblas.so" "$prefix/lib/libpython3_11.so" \
           "$prefix/include/python3.11/Python.h"; do
  test -s "$dep" || { echo "Falta dependencia: $dep" >&2; exit 1; }
done
hostpy="$work/host/py311/bin/python3.11"
"$hostpy" -c 'import sys; assert sys.version_info[:3] == (3,11,18)'

pydeps="$work/host/pydeps"
if [[ ! -x "$pydeps/bin/cython" || ! -x "$pydeps/bin/meson" ]]; then
  python3 -m pip install --break-system-packages --target "$pydeps" \
    "cython<3.1,>=0.29.34" "meson>=1.2.99,<1.6"
fi
export PYTHONPATH="$pydeps"
export PATH="$pydeps/bin:$PATH"

# Garantiza python-3.11.pc y openblas.pc para Meson en el prefijo destino.
mkdir -p "$prefix/lib/pkgconfig"
cat > "$prefix/lib/pkgconfig/python-3.11.pc" <<EOF
prefix=$prefix
exec_prefix=\${prefix}
libdir=\${exec_prefix}/lib
includedir=\${prefix}/include/python3.11

Name: Python
Description: Build a C extension for Python 3.11 Android
Version: 3.11.18
Libs: -L\${libdir} -lpython3_11 -lm
Cflags: -I\${includedir}
EOF

# OpenBLAS puede haber instalado openblas.pc; asegura include/openblas o include.
if [[ ! -s "$prefix/lib/pkgconfig/openblas.pc" ]]; then
  incdir="$prefix/include"
  [[ -d "$prefix/include/openblas" ]] && incdir="$prefix/include/openblas"
  cat > "$prefix/lib/pkgconfig/openblas.pc" <<EOF
prefix=$prefix
libdir=\${prefix}/lib
includedir=$incdir

Name: openblas
Description: OpenBLAS Android
Version: 0.3.34
Libs: -L\${libdir} -lopenblas -lm
Cflags: -I\${includedir}
EOF
fi

npbuild="$build/numpy"
mkdir -p "$npbuild/sysconfig"

# Adapta _sysconfigdata Android para que Meson lea cabeceras y EXT_SUFFIX del destino.
"$hostpy" - "$prefix" "$npbuild/sysconfig" <<'PY'
import glob, os, pprint, sys
prefix, outdir = sys.argv[1], sys.argv[2]
src = glob.glob(os.path.join(prefix, "lib", "_sysconfigdata_*.py"))
assert src, f"No _sysconfigdata_*.py in {prefix}/lib"
ns = {}
exec(open(src[0]).read(), ns)
vars_ = dict(ns["build_time_vars"])
vars_["INCLUDEPY"] = f"{prefix}/include/python3.11"
vars_["CONFINCLUDEPY"] = f"{prefix}/include/python3.11"
vars_["INCLUDEDIR"] = f"{prefix}/include"
vars_["LIBDIR"] = f"{prefix}/lib"
vars_["LIBPL"] = f"{prefix}/lib"
vars_["LDLIBRARY"] = "libpython3_11.so"
vars_["BLDLIBRARY"] = f"-L{prefix}/lib -lpython3_11"
vars_["EXT_SUFFIX"] = ".cpython-311.so"
vars_["SOABI"] = "cpython-311"
vars_["SHLIB_SUFFIX"] = ".so"
vars_["prefix"] = prefix
vars_["exec_prefix"] = prefix
vars_["base"] = prefix
vars_["installed_base"] = prefix
vars_["platbase"] = prefix
vars_["installed_platbase"] = prefix
with open(os.path.join(outdir, "_sysconfigdata_android.py"), "w") as f:
    f.write("build_time_vars = " + pprint.pformat(vars_) + "\n")
PY

cat > "$npbuild/cross-python.sh" <<EOS
#!/usr/bin/env bash
export PYTHONPATH="$npbuild/sysconfig"
export _PYTHON_SYSCONFIGDATA_NAME="_sysconfigdata_android"
exec "$hostpy" "\$@"
EOS
chmod +x "$npbuild/cross-python.sh"

case "$abi" in
  arm64-v8a)   mcpu_fam=aarch64; mcpu=armv8-a; longdouble="IEEE_QUAD_LE" ;;
  armeabi-v7a) mcpu_fam=arm;     mcpu=armv7-a; longdouble="IEEE_DOUBLE_LE" ;;
  x86_64)      mcpu_fam=x86_64;  mcpu=x86_64;  longdouble="IEEE_QUAD_LE" ;;
  x86)         mcpu_fam=x86;     mcpu=i686;    longdouble="IEEE_DOUBLE_LE" ;;
  riscv64)     mcpu_fam=riscv64; mcpu=rv64gc;  longdouble="IEEE_QUAD_LE" ;;
esac

cat > "$npbuild/cross.ini" <<EOF
[binaries]
c = '$CC'
cpp = '$CXX'
ar = '$AR'
strip = '$STRIP'
pkgconfig = 'pkg-config'
python = '$npbuild/cross-python.sh'
cython = '$pydeps/bin/cython'

[built-in options]
c_args = ['-fPIC', '-ffunction-sections', '-fdata-sections', '-ffile-prefix-map=$work=.', '-D__BIONIC_NO_PAGE_SIZE_MACRO', '-O2', '-I$prefix/include', '-I$prefix/include/python3.11', '-Wno-implicit-function-declaration']
cpp_args = ['-fPIC', '-ffunction-sections', '-fdata-sections', '-ffile-prefix-map=$work=.', '-D__BIONIC_NO_PAGE_SIZE_MACRO', '-O2', '-I$prefix/include', '-I$prefix/include/python3.11']
c_link_args = ['-Wl,-z,max-page-size=16384,-z,relro,-z,now,--gc-sections', '-L$prefix/lib', '-lpython3_11', '-lm']
cpp_link_args = ['-Wl,-z,max-page-size=16384,-z,relro,-z,now,--gc-sections', '-L$prefix/lib', '-lpython3_11', '-lm']

[properties]
needs_exe_wrapper = true
pkg_config_libdir = '$prefix/lib/pkgconfig'
longdouble_format = '$longdouble'

[host_machine]
system = 'android'
cpu_family = '$mcpu_fam'
cpu = '$mcpu'
endian = 'little'
EOF

# Meson requiere -Duse-ilp64=false y blas/lapack=openblas; desactiva SIMD agresivo en riscv64.
extra_opts=()
if [[ "$abi" == "riscv64" ]]; then
  extra_opts+=(-Ddisable-optimization=true)
fi

meson_py="$src/numpy/vendored-meson/meson/meson.py"
test -f "$meson_py" || { echo "Falta vendored-meson en $meson_py" >&2; exit 1; }
rm -rf "$npbuild/out"
python3 "$meson_py" setup "$npbuild/out" "$src/numpy" \
  --cross-file "$npbuild/cross.ini" \
  --prefix="$prefix" \
  --buildtype=release \
  -Dblas=openblas -Dlapack=openblas -Dallow-noblas=false -Duse-ilp64=false \
  -Dpython.platlibdir=lib/python3.11/site-packages \
  -Dpython.purelibdir=lib/python3.11/site-packages \
  "${extra_opts[@]}"

python3 "$meson_py" compile -C "$npbuild/out" -j "$jobs"
rm -rf "$prefix/lib/python3.11/site-packages/numpy"
python3 "$meson_py" install -C "$npbuild/out"

npdir="$prefix/lib/python3.11/site-packages/numpy"
sofile="$(find "$npdir" -name '_multiarray_umath*.so' | head -n 1)"
test -s "$sofile" || { echo "No se generó _multiarray_umath*.so" >&2; exit 1; }
"$READELF" -d "$sofile" | grep -q 'libpython3_11\.so' \
  || { echo "$sofile no enlaza libpython3_11.so" >&2; exit 1; }
"$READELF" -d "$sofile" | grep -q 'libopenblas\.so' \
  || { echo "$sofile no enlaza libopenblas.so" >&2; exit 1; }
bash "$tools_dir/check-elf.sh" "$abi" $(find "$npdir" -name '*.so')
