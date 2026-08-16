#!/usr/bin/env python3
"""Clean Python 3.7 .pyc decompiler for The Sims 4 mods.
Wraps uncompyle6/decompyle3 CLI and filters out parser trace/debug output.

Copyright (c) 2026 S David — MIT License, NO WARRANTY, NO SUPPORT.
Support is provided solely through open-sourcing this toolkit.

Usage:
  # Single file: decompile input.pyc -> output.py
  python3 decomp37_helper.py input.pyc output.py

  # Batch mode: decompile every .pyc under input_dir/ -> output_dir/
  # Preserves subdirectory structure. Both args must be directories.
  python3 decomp37_helper.py --batch input_dir output_dir
"""
import sys
import re
import os
import subprocess
import threading
import time

# ── Patterns that identify parser trace/debug lines (NOT Python source) ───────
TRACE_PATTERNS = [
    re.compile(r'::='),                                           # grammar rules
    re.compile(r'^--\s'),                                         # "-- Stacks of..."
    re.compile(r'^Instruction context'),                          # instruction context header
    re.compile(r'^->'),                                           # arrow context "-> ..." or just "->"
    re.compile(r'^Reduce .+ invalid'),                            # "Reduce ... invalid by check"
    re.compile(r'^L\.\s*\d+'),                                    # "L.  2:   8  ..." line markers
    re.compile(r'^\s+L\.\d+'),                                    # " L.1468  ..." indented markers
    re.compile(r'^\s+\d+\s+(?:LOAD|STORE|CALL|BUILD|MAKE|IMPORT|RETURN|POP|JUMP|GET|BINARY|UNARY|COMPARE|FORMAT|LIST|MAP|SET|DICT|UNPACK|ROT|DUP|RAISE|YIELD|FOR_ITER|COME_FROM|SETUP|WITH|EXCEPT|END|NOP|RESUME)\w*'),  # bytecode disasm
    re.compile(r'^\s+\d+_\d+\s+COME_FROM'),                       # "2_0  COME_FROM ..."
    # Any indented line starting with a Python bytecode instruction name
    re.compile(r'^\s+(?:LOAD|STORE|CALL|BUILD|MAKE|IMPORT|RETURN|POP|JUMP|GET|BINARY|UNARY|COMPARE|FORMAT|LIST|MAP|SET|DICT|UNPACK|ROT|DUP|RAISE|YIELD|FOR_ITER|COME_FROM|SETUP|WITH|EXCEPT|END|NOP|RESUME|LOAD_CLOSURE|LOAD_GLOBAL|LOAD_ARG|LOAD_CONST|LOAD_FAST|LOAD_NAME|LOAD_ATTR|LOAD_STR|LOAD_CODE|LOAD_DEREF|STORE_FAST|STORE_NAME|STORE_ATTR|STORE_SUBSCR|CALL_FUNCTION|BUILD_TUPLE|BUILD_LIST|BUILD_MAP|BUILD_SET|MAKE_FUNCTION|RETURN_VALUE|POP_TOP|POP_JUMP|JUMP_ABSOLUTE|JUMP_FORWARD|JUMP_IF|GET_ITER|BINARY_ADD|BINARY_SUBSCR|UNARY_NOT|COMPARE_OP|FORMAT_VALUE|BUILD_STRING|BUILD_CONST_KEY_MAP|UNPACK_SEQUENCE|ROT_TWO|ROT_THREE|DUP_TOP|RAISE_VARARGS|YIELD_VALUE|SETUP_LOOP|SETUP_WITH|WITH_CLEANUP|END_FINALLY|NOP|RESUME)\w*'),
]


def is_trace(line):
    """True if the line is parser debug output, not Python source."""
    s = line.rstrip()
    if not s:
        return False
    return any(p.search(s) for p in TRACE_PATTERNS)


# ── Spinner: prints animated progress to stderr while a task runs ─────────────
class Spinner:
    """Background-thread spinner that prints to stderr.

    Usage:
        sp = Spinner("decompiling packs.pyc")
        sp.start()
        ... do blocking work ...
        sp.stop()  # clears the spinner line
    """
    _frames = '⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏'

    def __init__(self, label='', stream=sys.stderr):
        self._label = label
        self._stream = stream
        self._thread = None
        self._stop = threading.Event()
        self._start_time = 0.0

    def start(self):
        self._stop.clear()
        self._start_time = time.time()
        self._thread = threading.Thread(target=self._spin, daemon=True)
        self._thread.start()

    def stop(self, final_msg=None):
        self._stop.set()
        if self._thread:
            self._thread.join()
        # Clear the spinner line
        self._stream.write('\r\033[K')
        self._stream.flush()
        if final_msg:
            self._stream.write(final_msg + '\n')
            self._stream.flush()

    def elapsed(self):
        return time.time() - self._start_time

    def _spin(self):
        i = 0
        while not self._stop.is_set():
            frame = self._frames[i % len(self._frames)]
            elapsed = time.time() - self._start_time
            self._stream.write(f'\r  {frame} {self._label} ({elapsed:.0f}s)')
            self._stream.flush()
            time.sleep(0.2)
            i += 1


def run_decompiler(cmd, pyc_path, label=''):
    """Run a decompiler CLI and return filtered output lines.
    Shows a spinner while the subprocess runs."""
    sp = Spinner(label or f'decompiling {os.path.basename(pyc_path)}')
    sp.start()
    try:
        result = subprocess.run(cmd + [pyc_path], capture_output=True, text=True)
    finally:
        sp.stop()
    lines = result.stdout.split('\n')
    return [l for l in lines if not is_trace(l)]


def count_code_lines(lines):
    """Count lines that look like actual Python source (not comments/blanks)."""
    count = 0
    for l in lines:
        s = l.strip()
        if s and not s.startswith('#'):
            count += 1
    return count


def decompile(pyc_path, label=''):
    """Try uncompyle6 first, fall back to decompyle3; return clean Python source."""
    base = os.path.basename(pyc_path)
    # Try uncompyle6 first (generally cleaner output)
    lines = run_decompiler(["uncompyle6"], pyc_path, label=f'uncompyle6 {base}')
    code_count = count_code_lines(lines)

    # If uncompyle6 produced no real code, try decompyle3
    if code_count < 3:
        alt_lines = run_decompiler(["decompyle3"], pyc_path, label=f'decompyle3 {base}')
        alt_count = count_code_lines(alt_lines)
        if alt_count > code_count:
            lines = alt_lines
            code_count = alt_count

    # Strip leading/trailing blank lines
    while lines and lines[0].strip() == '':
        lines.pop(0)
    while lines and lines[-1].strip() == '':
        lines.pop()

    return '\n'.join(lines) + '\n'


def ensure_decompilers():
    """Install uncompyle6 and decompyle3 if not already present."""
    for pkg in ("uncompyle6", "decompyle3"):
        # Check if already installed
        check = subprocess.run([sys.executable, "-c", f"import {pkg}"],
                               capture_output=True)
        if check.returncode == 0:
            continue
        sp = Spinner(f'pip install {pkg}')
        sp.start()
        try:
            subprocess.run([sys.executable, "-m", "pip", "install", "-q", pkg],
                           capture_output=True, timeout=120)
        finally:
            sp.stop(final_msg=f'  installed {pkg}')


def decompile_single(pyc_path, output_path, label=''):
    """Decompile a single .pyc file and write to output_path."""
    source = decompile(pyc_path, label=label)
    os.makedirs(os.path.dirname(output_path) or '.', exist_ok=True)
    with open(output_path, 'w') as f:
        f.write(source)
    return len(source)


def count_pyc_files(input_dir):
    """Count total .pyc files under input_dir (excluding __pycache__)."""
    total = 0
    for root, dirs, files in os.walk(input_dir):
        dirs[:] = [d for d in dirs if d != '__pycache__']
        total += sum(1 for f in files if f.endswith('.pyc'))
    return total


def batch_decompile(input_dir, output_dir):
    """Decompile every .pyc file under input_dir into output_dir,
    preserving subdirectory structure. Returns (success_count, error_count)."""
    ensure_decompilers()

    total = count_pyc_files(input_dir)
    if total == 0:
        print("  no .pyc files found", file=sys.stderr)
        return 0, 0

    print(f"  found {total} .pyc file(s) to decompile", file=sys.stderr)

    success = 0
    errors = 0
    current = 0

    for root, dirs, files in os.walk(input_dir):
        # Skip __pycache__ directories
        dirs[:] = [d for d in dirs if d != '__pycache__']

        for fname in sorted(files):
            if not fname.endswith('.pyc'):
                continue

            current += 1
            pyc_path = os.path.join(root, fname)
            rel_path = os.path.relpath(pyc_path, input_dir)
            py_rel = rel_path[:-4] + '.py'  # .pyc -> .py
            out_path = os.path.join(output_dir, py_rel)
            prefix = f'[{current}/{total}]'

            try:
                size = decompile_single(pyc_path, out_path, label=f'{prefix} {rel_path}')
                print(f'  {prefix} OK   {rel_path} -> {py_rel} ({size} bytes)', file=sys.stderr)
                success += 1
            except Exception as e:
                print(f'  {prefix} FAIL {rel_path}: {e}', file=sys.stderr)
                errors += 1

    return success, errors


def main():
    if len(sys.argv) < 2:
        print("Usage: decomp37_helper.py input.pyc [output.py]", file=sys.stderr)
        print("       decomp37_helper.py --batch input_dir output_dir", file=sys.stderr)
        sys.exit(1)

    if sys.argv[1] == '--batch':
        if len(sys.argv) < 4:
            print("Usage: decomp37_helper.py --batch input_dir output_dir", file=sys.stderr)
            sys.exit(1)
        input_dir = sys.argv[2]
        output_dir = sys.argv[3]
        if not os.path.isdir(input_dir):
            print(f"error: not a directory: {input_dir}", file=sys.stderr)
            sys.exit(1)
        os.makedirs(output_dir, exist_ok=True)
        success, errors = batch_decompile(input_dir, output_dir)
        print(f"\nbatch complete: {success} OK, {errors} failed", file=sys.stderr)
        sys.exit(1 if errors > 0 else 0)

    # Single-file mode
    ensure_decompilers()
    pyc_path = sys.argv[1]
    base = os.path.basename(pyc_path)

    sp = Spinner(f'decompiling {base}')
    sp.start()
    try:
        source = decompile(pyc_path)
    finally:
        sp.stop()

    if len(sys.argv) >= 3:
        output_path = sys.argv[2]
        os.makedirs(os.path.dirname(output_path) or '.', exist_ok=True)
        with open(output_path, 'w') as f:
            f.write(source)
        print(f"wrote {output_path} ({len(source)} bytes)", file=sys.stderr)
    else:
        sys.stdout.write(source)


if __name__ == '__main__':
    main()
