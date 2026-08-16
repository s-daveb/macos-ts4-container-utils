```text
        +-----------------------+
       /                       /|
      /    .--. !!!           / |
     /    |o_o |   ,--. sss  /  |
    /     |:_/ |   |º º-_-  /   |
   /     //   \ \  \  /    |    |
  +-----((     ))---| |----+----+
  |     /'\_   _/'\ \ \    |    /
  |     \___)=(___/  \  \  |   /
  |       _/\_/\_/\/\/  |  |  /
  |      /____________ /   | /
  +------------------------+/
```

# macos-ts4-container-utils

Containerized Sims 4 mod build tools for Apple Silicon Macs

## The Rabbit Hole

As anyone who's played games with mods knows, things rarely go according to plan. Unfortunately, when you've got a background in breaking and building software, curiosity sometimes gets you. It got the best of me.

This specific adventure began when I was trying to fix a bug where certain actions in the game would inexplicably get canceled - a maddening problem that required diving deep into the underlying mod script. To fix this, I needed to decompile and recompile Python 3.7 bytecode for a Sims 4 script mod.
That said, just finding a binary for python3.7 on macOS for an Apple Silicon Mac was an ordeal. When that didn't work, I attempted to run Python 3.7 in Rosetta 2, much to my disappointment; that created other issues in my shell environments, with broken Python paths and module resolutions.

As it happened, I'd been messing around with Apple's new `container` CLI for a different side project. I thought: what if I just run the compiler in a Linux container? One prompt-engineered wrapper later, I had a shell script that spins up `python:3.7-alpine`, mounts my source directory, compiles it to 3.7 bytecode, and hands the `.pyc` files back. It worked.

Later, while debugging another module's "tuning" files (XML-like data in a proprietary Maxis format) I realized that there were tools for working with `.package` files, that required nodejs and npm packages.  Given that I was already using containers for python environments that clashed with my host system, I decided to do the same for those tools. 

This toolkit packages Python 3.7, Node.js, and the necessary decompilers into a single OCI image—one clean, dependency-free solution for users on systems that can't run Python3.7, but have working linux containerization support. 

## What's in the box

| Command | Does |
|---------|------|
| `ts4-pycomp37` | Compile `.py` sources to Python 3.7 `.pyc` bytecode |
| `ts4-pydecomp37` | Decompile 3.7 `.pyc` back to `.py` (uncompyle6 / decompyle3) |
| `ts4-package` | Build a `.package` file from a `data-layer` folder (XML, binary, `.properties`) |
| `ts4-inspect` | Inspect `.package` files: string tables, duplicate data, dump strings |
| `ts4-shell` | Run arbitrary s4-shell-tools commands in the container |

All four run inside a single `ts4builder` container image (built automatically on first use). The image is based on `python:3.7-alpine` with Node.js and s4-shell-tools layered on top.

## Requirements

A container runtime. The scripts auto-detect in this order:

1. **Apple `container`** — `brew install container` (recommended on macOS 15+)
2. **podman** — `brew install podman`
3. **docker** — `brew install colima` or Docker Desktop

That's it. No Python 3.7, no Node, no Sims 4 Studio required on your host.

## Installation

```sh
./install.sh
```

This copies scripts and library files to `~/.local/share/macos-ts4-container-utils/`, then asks you for a directory in your `$PATH` where it will create symlinks (e.g. `/usr/local/bin`, `~/.local/bin`).

To install non-interactively:

```sh
./install.sh /usr/local/bin
```

## Quick start

After installation, verify the tools are on your `$PATH`:

```sh
ts4-pycomp37 --help
```

> **First run is slow.** The `ts4builder` container image builds automatically on first invocation of any command.

### Compile Python to Sims 4 bytecode

```sh
# Single file
ts4-pycomp37 scripts/my_mod.py build/my_mod.pyc

# Batch: compile every .py in src/ into build_compiled/
ts4-pycomp37 src/ build_compiled/
```

### Decompile Sims 4 bytecode back to Python

```sh
# Single file
ts4-pydecomp37 build/my_mod.pyc decompiled/my_mod.py

# Batch: decompile every .pyc in build/ into build_decompiled/
ts4-pydecomp37 build/ build_decompiled/
```

### Build a .package from the data layer

```sh
# Build my_mod.package from XML, binary, and .properties files in data-layer/
ts4-package data-layer/ my_mod.package
```

The tool separates `.properties` (string tables) from `.xml`/`.binary` (behavior data) and generates the build config internally.

### Inspect .package files

```sh
# List string tables and their string counts
ts4-inspect string-summary my_mod.package

# Extract all strings as .properties files
ts4-inspect dump-strings my_mod.package strings_export/

# Find duplicate tuning files across a folder of packages
ts4-inspect find-duplicate-tuning ./Mods
```

See also [Usage with a Makefile](#usage-with-a-makefile) for integrating these into a build pipeline.

### Run arbitrary s4-shell-tools commands

`ts4-shell` mounts your current directory at `/work` and passes all arguments directly to s4-shell-tools. Use it for any command the dedicated wrappers don't cover:

```sh
# Build with a custom config
ts4-shell build --config build.yml

# Run any s4-shell-tools subcommand
ts4-shell string-summary my_mod.package
ts4-shell dump-strings my_mod.package --output strings_export/
```

## Uninstallation

```sh
./uninstall.sh
```

Removes all symlinks from your `$PATH` and deletes the install directory. The container image is left alone — remove it manually if desired:

```sh
container image rm ts4builder    # Apple container
podman rmi ts4builder            # podman
docker rmi ts4builder            # docker
```

## Usage with a Makefile

These tools are designed to be called from a mod project's Makefile. Example:

```makefile
BEHAVIORS_DIR = behaviors
BUILD_DIR = build_compiled
PACKAGE_NAME = my_mod

all: build build-package package

build:
	ts4-pycomp37 $(BEHAVIORS_DIR)/ $(BUILD_DIR)/

build-package:
	ts4-package data-layer/ $(PACKAGE_NAME).package

package: build
	cd $(BUILD_DIR) && zip -r ../$(PACKAGE_NAME).ts4script .

clean:
	rm -rf $(BUILD_DIR) $(PACKAGE_NAME).ts4script $(PACKAGE_NAME).package
```

## Environment variables

| Variable | Default | Description |
|----------|---------|-------------|
| `TS4_CPUS` | `1` | Container CPU limit |
| `TS4_MEM` | `512M` | Container memory limit |
| `TS4_IMAGE_NAME` | `ts4builder` | Container image name |
| `TS4_PIP_CACHE` | `~/.cache/ts4-pip` | pip cache mount for decompiler fallback |

## Inspecting packages

```sh
# List string tables and their string counts
ts4-inspect string-summary my_mod.package

# Extract all strings as .properties files
ts4-inspect dump-strings my_mod.package strings_export/

# Find duplicate tuning files across a folder of packages
ts4-inspect find-duplicate-tuning ./Mods
```

## Project structure

```
macos-ts4-container-utils/
  libexec/
    ts4-pycomp37       Python 3.7 compiler wrapper
    ts4-pydecomp37     Python 3.7 decompiler wrapper
    ts4-package        .package builder wrapper
    ts4-inspect        .package inspector wrapper
    ts4-shell          Arbitrary s4-shell-tools command wrapper
  lib/
    container-detect.sh   Shared OCI runtime detection (container/podman/docker)
    ContainerFile         Image definition (python:3.7-alpine + node + s4-shell-tools)
    entrypoint.sh         In-container tool dispatcher
    decomp37_helper.py    Decompilation helper with parser noise filtering
  third_party/
    macos-ts4-container-utils/   Gitea mirror (subtree)
  scripts/
    ts4-*              Symlinks to gitea subtree libexec/ scripts
  install.sh
  uninstall.sh
```

## Gitea mirror (subtree)

The gitea repository at `crystalsoft/macos-ts4-container-utils.git` is embedded at `third_party/macos-ts4-container-utils/` using git subtree. The `scripts/` directory contains symlinks to the mirrored tools for convenient access.

To sync changes from gitea:
```sh
git subtree pull --prefix=third_party/macos-ts4-container-utils gitea devel --squash
```

To push changes back to gitea:
```sh
git subtree push --prefix=third_party/macos-ts4-container-utils gitea devel
```

## Acknowledgments

This toolkit is a thin shell wrapper. The real work is done by these projects and the people behind them:

- **[Python](https://www.python.org/)** — the CPython team, specifically for Python 3.7, which Sims 4 script mods target.
- **[uncompyle6](https://github.com/mstrosaker/uncompyle6)** and **[decompyle3](https://github.com/mstrosaker/decompyle3)** — Python 3.7 bytecode decompilers by M. Strosaker.
- **[s4-shell-tools](https://www.npmjs.com/package/@simsonianlibrary/s4-shell-tools)** — the `@simsonianlibrary/s4-shell-tools` maintainers for the Node.js tooling that builds and inspects `.package` files.
- **[Docker](https://www.docker.com/)**, **[Podman](https://podman.io/)**, and **Apple's `container` CLI** — the OCI runtime ecosystems that make containerized builds possible on macOS.

Without these projects, this toolkit would not exist.

## License

MIT — Copyright (c) 2026 S David. See [LICENSE](LICENSE).

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND.

No support is provided or implied. The sole form of "support" is the open-sourcing of this toolkit under the MIT License — you are free to read, modify, fork, and extend the code yourself. Do not expect bug fixes, feature requests, responses to issues, or any other form of direct assistance.
