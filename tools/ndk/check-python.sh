#!/usr/bin/env bash
source "$(dirname "$0")/android.sh" "$1"
dest="$build/python-test/runtime"
python3 "$tools_dir/package-python.py" "$dest" "$abi"
export RUNTIME_LIBS="$dest/jniLibs/$abi"
export RUNTIME_PYTHONPATH="$dest/assets/python/python311.zip:$dest/assets/python/$abi.zip"
TIMEOUT=180 bash "$tools_dir/run-android.sh" "$abi" "$RUNTIME_LIBS/libpython_bin.so" -c '
import sys, ctypes, math, struct, json, zlib, decimal, code, sysconfig
assert sys.version_info[:3] == (3, 11, 18)
assert ctypes.sizeof(ctypes.c_void_p) == sysconfig.get_config_var("SIZEOF_VOID_P")
assert math.factorial(7) == 5040
assert json.loads(zlib.decompress(zlib.compress(b"[42]"))) == [42]
print(sys.version.split()[0], struct.calcsize("P") * 8, "bits", math.factorial(7))
'
