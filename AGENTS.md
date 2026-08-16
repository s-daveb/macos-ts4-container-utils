# AGENTS.md

## What this is

Shell-script toolkit that wraps Sims 4 mod build tools (Python 3.7 compile/decompile, `.package` build/inspect) so they run in a Linux container on macOS ARM64. No host-side Python, Node, or Sims 4 Studio required.

## Architecture (two-layer)

Every command follows the same flow:

```
libexec/<command>  →  lib/container-detect.sh  →  run ts4builder image  →  lib/entrypoint.sh  →  tool logic
(host shell)          (detects OCI runtime)        (container)             (dispatcher)          (python/node)
```

- **`libexec/`** — four host-side wrappers (`ts4-pycomp37`, `ts4-pydecomp37`, `ts4-package`, `ts4-inspect`). Each resolves its own real path (follows symlinks), sources `container-detect.sh`, ensures the image exists, mounts dirs, and calls `run_image`.
- **`lib/container-detect.sh`** — sourced (not executed). Provides `detect_container`, `ensure_image`, `build_image`, `run_image`. Runtime preference: Apple `container` → podman → docker.
- **`lib/entrypoint.sh`** — in-container dispatcher. Receives a tool name (`pycomp`/`decomp`/`package`/`inspect`) and runs the actual work.
- **`lib/ContainerFile`** — Dockerfile-compatible image definition. Base `python:3.7-alpine` + node + `uncompyle6`/`decompyle3` + `@simsonianlibrary/s4-shell-tools`.
- **`lib/decomp37_helper.py`** — runs inside container. Tries `uncompyle6` first, falls back to `decompyle3` if output < 3 code lines. Filters parser trace/debug noise via regex.

## No tests, no linter, no build system

There is no test suite, linter, type checker, or package manager. The host side is pure POSIX `sh`. All dependencies live inside the container image. Verify changes by running the commands themselves against sample files.

## Conventions

- **POSIX `sh`, not bash.** All scripts use `set -e`. No arrays, no `[[ ]]`, no bashisms.
- **Symlink-resolving preamble.** Every `libexec/` script has the same 10-line block that follows symlinks to find its real location, then sets `LIB_DIR` relative to it. Don't break this pattern — installed scripts are symlinks.
- **`run_image` argument convention.** Options go before `--`, command args after: `run_image "$IMG" -v "$src:/work" -- pycomp /work /output`.
- **`.pyc` renaming.** `py_compile` produces `.cpython-37.pyc`; entrypoint renames to bare `.pyc` (Sims 4 requirement).
- **`package` tool file separation.** Entry point splits `.properties` (string tables) from `.xml`/`.binary` (behavior data) into `behaviors/` and `strings/`, generates `build.yml` dynamically, then calls s4-shell-tools.
- **Copyright header.** Every file starts with `Copyright (c) 2026 S David — MIT License, NO WARRANTY, NO SUPPORT.`

## Install / uninstall

- `./install.sh [symlink_dir]` — copies to `~/.local/share/macos-ts4-container-utils/`, symlinks commands into a `$PATH` dir.
- `./uninstall.sh` — scans all `$PATH` dirs for symlinks matching `*macos-ts4-container-utils*`, removes them, deletes install dir. Does not remove the container image.

## Environment variables

| Variable | Default | Purpose |
|----------|---------|---------|
| `TS4_CPUS` | `1` | Container CPU limit |
| `TS4_MEM` | `512M` | Container memory limit |
| `TS4_IMAGE_NAME` | `ts4builder` | Container image name |
| `TS4_PIP_CACHE` | `~/.cache/ts4-pip` | pip cache mount (decompiler fallback) |
| `TS4_LIB_DIR` | `../lib` (relative to script) | Override `lib/` location |

## Gotchas

- The container image is built **on first run**, not during `install.sh`. First invocation of any command will be slow.
- `container-detect.sh` must be sourced, not executed — it sets globals (`CONTAINER_CMD`, `CONTAINER_TYPE`, `CONTAINER_OK`) and defines functions.
- `decomp37_helper.py` uses a background spinner thread on stderr; test captures that only check stdout will miss its output.
- Apple `container` CLI uses `container image list` (not `container images`) and `container build` (not `container build .` with a tag flag pattern identical to docker).

## Gitea subtree

The gitea mirror at `third_party/macos-ts4-container-utils/` is managed via git subtree:

```sh
# Pull changes from gitea
git subtree pull --prefix=third_party/macos-ts4-container-utils gitea devel --squash

# Push changes to gitea
git subtree push --prefix=third_party/macos-ts4-container-utils gitea devel
```

The `scripts/` directory contains symlinks to the subtree's `libexec/` scripts. These symlinks use relative paths and work as long as the subtree is present.
