#!/usr/bin/env bash
# Cubic Battle — build script (Odin + raylib).
#
# Usage:
#   ./build.sh          # build ./build/cubic-battle
#   ./build.sh --check  # type-check only (odin check src)
#
# Requirements: odin compiler, gcc (for py_stubs.c), X11 runtime libs.
# The script auto-detects the compiler ($ODIN, PATH, /tmp/Odin/odin) and, when
# the bundled static raylib is unavailable (git-LFS pointer), provisions the
# shared raylib from the pypi wheel `raylib==6.2.0.0`.
set -euo pipefail
cd "$(dirname "$0")"

# --- Odin compiler ----------------------------------------------------------
if [ -n "${ODIN:-}" ]; then
  ODIN_BIN="$ODIN"
elif command -v odin >/dev/null 2>&1; then
  ODIN_BIN="$(command -v odin)"
elif [ -x /tmp/Odin/odin ]; then
  ODIN_BIN=/tmp/Odin/odin
else
  echo "error: odin compiler not found (set \$ODIN or add it to PATH)" >&2
  exit 1
fi
ODIN_ROOT_DIR="$(cd "$(dirname "$ODIN_BIN")" && pwd)"
export ODIN_ROOT="${ODIN_ROOT:-$ODIN_ROOT_DIR}"

# --- LLVM toolchain used to build odin itself (karellen wheels in sandbox) ---
if [ -d /tmp/llvm/prefix/bin ]; then
  CORE=/tmp/llvm/ex_karellen_llvm_core/karellen_llvm_core-22.1.8.data/data
  export PATH="/tmp/llvm/prefix/bin:$PATH"
  export LD_LIBRARY_PATH="$CORE/lib:$CORE/lib/x86_64-unknown-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  export LIBRARY_PATH="$CORE/lib/x86_64-unknown-linux-gnu:/tmp/llvm/symlinks${LIBRARY_PATH:+:$LIBRARY_PATH}"
fi

if [ "${1:-}" = "--check" ]; then
  "$ODIN_BIN" check src
  exit $?
fi

# --- raylib -----------------------------------------------------------------
LIBA="$ODIN_ROOT/vendor/raylib/linux/libraylib.a"
LIBSO="$ODIN_ROOT/vendor/raylib/linux/libraylib.so.620"
is_elf() { [ -f "$1" ] && [ "$(head -c 4 "$1" | od -An -c | tr -d ' \n')" = "177ELF" ]; }

USE_SHARED=false
if [ -f "$LIBA" ] && [ "$(head -c 4 "$LIBA")" = '!<arch' ]; then
  USE_SHARED=false   # official Odin: real static raylib, link as-is
else
  USE_SHARED=true    # bundled copy is a git-LFS pointer -> use the shared build
  if ! is_elf "$LIBSO"; then
    mkdir -p deps
    SRC=""
    if is_elf deps/libraylib.so.620; then
      SRC=deps/libraylib.so.620
    else
      for f in /tmp/raywheel/ex/raylib/_raylib_cffi*.so; do
        if is_elf "$f"; then SRC="$f"; break; fi
      done
    fi
    if [ -z "$SRC" ]; then
      echo "downloading raylib wheel from pypi..."
      URL="$(python3 -c "import json,urllib.request;d=json.load(urllib.request.urlopen('https://pypi.org/pypi/raylib/6.2.0.0/json'));print(next(u['url'] for u in d['urls'] if 'cp311' in u['filename'] and 'x86_64' in u['filename']))")"
      curl -fsSL -o deps/raylib.whl "$URL"
      python3 -c "import zipfile;zipfile.ZipFile('deps/raylib.whl').extract('raylib/_raylib_cffi.cpython-311-x86_64-linux-gnu.so','deps/x')"
      cp deps/x/raylib/_raylib_cffi.cpython-311-x86_64-linux-gnu.so deps/libraylib.so.620
      SRC=deps/libraylib.so.620
    fi
    cp "$SRC" "$LIBSO"
  fi
fi

# --- Python symbol stubs (referenced by the CFFI raylib .so) ----------------
mkdir -p build
gcc -c -O2 -o build/py_stubs.o py_stubs.c

# --- link flags -------------------------------------------------------------
EXTRA=""
if [ "$USE_SHARED" = true ]; then
  EXTRA="-rdynamic -Wl,-rpath,$ODIN_ROOT/vendor/raylib/linux"
  OLD_IFS=$IFS; IFS=:
  for d in /tmp/llvm/symlinks ${LIBRARY_PATH:-}; do
    if [ -n "$d" ] && [ -d "$d" ]; then EXTRA="$EXTRA -L$d"; fi
  done
  IFS=$OLD_IFS
  EXTRA="$EXTRA $PWD/build/py_stubs.o"
  DEFINE=true
else
  DEFINE=false
fi

"$ODIN_BIN" build src \
  -out:build/cubic-battle \
  -define:RAYLIB_SHARED="$DEFINE" \
  -extra-linker-flags:"$EXTRA"

echo "built: build/cubic-battle"
echo "run:   ./build/cubic-battle          (needs a display)"
echo "       ./build/cubic-battle --smoke  (headless logic test)"
