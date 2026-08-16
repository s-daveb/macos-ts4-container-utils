#!/bin/sh
# entrypoint.sh - Tool dispatcher for the ts4builder container image
#
# Copyright (c) 2026 S David — MIT License, NO WARRANTY, NO SUPPORT.
# Support is provided solely through open-sourcing this toolkit.
#
# Usage: entrypoint.sh <tool> [args...]
#   pycomp  <input_dir> <output_dir>               Compile .py files to 3.7 .pyc
#   decomp  <input.pyc> <output.py>                Decompile single .pyc to .py
#   decomp  --batch <input_dir> <output_dir>        Batch decompile .pyc to .py
#   package <input_dir> <output_dir> <output_name>  Build .package from XML/properties
#   inspect <subcmd> [args...]                      Run s4-shell-tools inspection commands

set -e

TOOL="$1"
shift

case "$TOOL" in
    pycomp)
        INPUT="${1:-/work}"
        OUTPUT="${2:-/output}"
        python3 -c '
import py_compile, os, sys

src = "'"$INPUT"'"
dst = "'"$OUTPUT"'"
count = 0
errors = 0

for root, dirs, files in os.walk(src):
    dirs[:] = [d for d in dirs if d != "__pycache__"]
    for f in files:
        if not f.endswith(".py"):
            continue
        py = os.path.join(root, f)
        rel = os.path.relpath(py, src)
        pyc_rel = rel[:-3] + ".pyc"
        out_pyc = os.path.join(dst, pyc_rel)
        os.makedirs(os.path.dirname(out_pyc), exist_ok=True)
        try:
            py_compile.compile(py, cfile=out_pyc, doraise=True)
            count += 1
        except py_compile.PyCompileError as e:
            print(f"  FAIL {rel}: {e}", file=sys.stderr)
            errors += 1

print(f"compiled {count} file(s), {errors} error(s)")
sys.exit(1 if errors else 0)
'
        find "$OUTPUT" -name "*.cpython-37.pyc" | while read f; do
            d=$(dirname "$f")
            b=$(basename "$f" .cpython-37.pyc)
            mv "$f" "$d/$b.pyc"
        done
        ;;

    decomp)
        python3 /opt/decomp37_helper.py "$@"
        ;;

    package)
        INPUT="${1:-/work}"
        OUTPUT="${2:-/output}"
        OUTNAME="${3:-mod.package}"

        BUILD_DIR="/tmp/build"
        mkdir -p "$BUILD_DIR/src" "$BUILD_DIR/strings"

        for f in "$INPUT"/*; do
            [ -f "$f" ] || continue
            fname=$(basename "$f")
            case "$fname" in
                *.properties)
                    cp "$f" "$BUILD_DIR/strings/"
                    ;;
                *.xml)
                    echo "$fname" | grep -qi "stringtable" && continue
                    cp "$f" "$BUILD_DIR/src/"
                    ;;
            esac
        done

        TUNING_COUNT=$(ls "$BUILD_DIR/src/" 2>/dev/null | wc -l)
        if [ "$TUNING_COUNT" -eq 0 ]; then
            echo "Error: No tuning XML files found" >&2
            exit 1
        fi

        cat > "$BUILD_DIR/build.yml" <<YML
output: build
exclude:
  - node_modules
packages:
  - name: $OUTNAME
    files:
      - src/**/*.xml
YML

        STBL_COUNT=$(ls "$BUILD_DIR/strings/" 2>/dev/null | wc -l)
        if [ "$STBL_COUNT" -gt 0 ]; then
            cat >> "$BUILD_DIR/build.yml" <<YML

strings:
  - name: ${OUTNAME%.package}_strings.package
    files:
      - strings/**/*.properties

merges:
  - name: $OUTNAME
    combineStrings: true
    files:
      - build/$OUTNAME
      - build/${OUTNAME%.package}_strings.package
YML
        fi

        cd "$BUILD_DIR"
        node /opt/s4shelltools/node_modules/@simsonianlibrary/s4-shell-tools/dist/S4ShellTools.js build --config "$BUILD_DIR/build.yml"

        cp "$BUILD_DIR/build/$OUTNAME" "$OUTPUT/"
        ;;

    inspect)
        SUBCMD="$1"
        shift
        node /opt/s4shelltools/node_modules/@simsonianlibrary/s4-shell-tools/dist/S4ShellTools.js "$SUBCMD" "$@"
        ;;

    shell)
        node /opt/s4shelltools/node_modules/@simsonianlibrary/s4-shell-tools/dist/S4ShellTools.js "$@"
        ;;

    *)
        echo "Unknown tool: $TOOL" >&2
        echo "Available tools: pycomp, decomp, package, inspect, shell" >&2
        exit 1
        ;;
esac
