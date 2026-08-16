# container-detect.sh - Shared container runtime detection and image management
#
# Copyright (c) 2026 S David — MIT License, NO WARRANTY, NO SUPPORT.
# Support is provided solely through open-sourcing this toolkit.
#
# Detects available OCI container runtime in preference order:
#   1. Apple `container` (brew install container)
#   2. podman
#   3. docker
#
# Provides helpers for building and running named images:
#   detect_container
#   container_image_exists <image_name>
#   build_image <image_name> <context_dir>
#   run_image <image_name> [run_args...]
#
# Usage:
#   source container-detect.sh
#   detect_container && echo "Using: $CONTAINER_CMD ($CONTAINER_TYPE)"
#   container_image_exists myimage || build_image myimage ./lib
#   run_image myimage -v /host:/guest pycomp /work /output

CONTAINER_CMD=""
CONTAINER_TYPE=""
CONTAINER_OK="no"

# Detect available container runtime
detect_container() {
    # Try Apple container first
    if command -v container >/dev/null 2>&1; then
        if container list >/dev/null 2>&1; then
            CONTAINER_CMD="container"
            CONTAINER_TYPE="container"
            CONTAINER_OK="yes"
            return 0
        fi
    fi

    # Try podman
    if command -v podman >/dev/null 2>&1; then
        if podman info >/dev/null 2>&1; then
            CONTAINER_CMD="podman"
            CONTAINER_TYPE="podman"
            CONTAINER_OK="yes"
            return 0
        fi
    fi

    # Try docker
    if command -v docker >/dev/null 2>&1; then
        if docker info >/dev/null 2>&1; then
            CONTAINER_CMD="docker"
            CONTAINER_TYPE="docker"
            CONTAINER_OK="yes"
            return 0
        fi
    fi

    CONTAINER_OK="no"
    return 1
}

# Check if an image exists locally
# Usage: container_image_exists <image_name>
container_image_exists() {
    _img="$1"
    case "$CONTAINER_TYPE" in
        container)
            container image list --quiet 2>/dev/null | grep -qE "^${_img}(:latest)?$"
            ;;
        podman|docker)
            $CONTAINER_CMD images --format '{{.Repository}}:{{.Tag}}' 2>/dev/null | grep -qx "${_img}:latest"
            ;;
    esac
}

# Build an image from a ContainerFile in the given context directory
# Usage: build_image <image_name> <context_dir>
build_image() {
    _img="$1"
    _ctx=$(cd "$2" && pwd)
    echo "Building image: $_img"
    case "$CONTAINER_TYPE" in
        container)
            container build -t "$_img" -f "$_ctx/ContainerFile" "$_ctx"
            ;;
        podman|docker)
            $CONTAINER_CMD build -t "$_img" -f "$_ctx/ContainerFile" "$_ctx"
            ;;
    esac
}

# Run a one-shot container from an image
# Usage: run_image <image_name> [run_opts...] -- [cmd_args...]
#   -v and other run options go before --
#   command arguments go after -- (passed to the entrypoint)
run_image() {
    _img="$1"
    shift
    _opts=""
    while [ $# -gt 0 ] && [ "$1" != "--" ]; do
        _opts="$_opts '$1'"
        shift
    done
    shift 2>/dev/null || true
    _cmd=""
    while [ $# -gt 0 ]; do
        _cmd="$_cmd '$1'"
        shift
    done
    eval "$CONTAINER_CMD run --rm -c ${TS4_CPUS:-1} -m ${TS4_MEM:-512M} $_opts '$_img' $_cmd"
}

# Ensure an image exists, building it if necessary
# Usage: ensure_image <image_name> <context_dir>
ensure_image() {
    _img="$1"
    _ctx="$2"
    if ! container_image_exists "$_img"; then
        build_image "$_img" "$_ctx"
    fi
}

# Print container runtime info
print_container_info() {
    if [ "$CONTAINER_OK" = "yes" ]; then
        echo "Container runtime: $CONTAINER_CMD ($CONTAINER_TYPE)"
    else
        echo "No container runtime found" >&2
        echo "Please install one of: Apple container (brew install container), podman, or docker" >&2
    fi
}
