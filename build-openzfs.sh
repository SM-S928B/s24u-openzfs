#!/usr/bin/env bash

set -euo pipefail

if (( $# != 2 )); then
    echo 'Usage: bash build-openzfs.sh KERNEL_WORKSPACE OUTPUT_DIR' >&2
    exit 2
fi

script_dir=$(cd "$(dirname "$0")" && pwd)
kernel=$(cd "$1" && pwd)
mkdir -p "$2"
output=$(cd "$2" && pwd)
kit="$kernel/baseline-thin-out/dist"
source_dir="$script_dir/openzfs"
source_commit=$(git -C "$script_dir" rev-parse HEAD:openzfs)
if [[ $(git -C "$source_dir" rev-parse HEAD 2>/dev/null) != "$source_commit" ]]; then
    echo 'Check out the pinned OpenZFS commit with git submodule update --init.' >&2
    exit 1
fi
if ! git -C "$source_dir" diff --cached --quiet HEAD --; then
    echo 'The OpenZFS submodule index differs from its pinned commit.' >&2
    exit 1
fi
boot_sha=d15236ee4d0241bfb40274bfb752460505b199475e0bb89faa029b3cfa203035
(
    cd "$kit"
    sha256sum -c --strict SHA256SUMS
    printf '%s  %s\n' "$boot_sha" boot-baseline-thin-unsigned.img | sha256sum -c --strict -
)

git -C "$source_dir" checkout-index --all --force --prefix="$output/openzfs-source/"
# The release tarball includes this header. A Git checkout generates it.
printf '#define\tZFS_META_GITREV "%s"\n' "$source_commit" > "$output/openzfs-source/include/zfs_gitrev.h"
(cd "$output/openzfs-source" && bash ./autogen.sh) 2>&1 | tee "$output/autogen.log"

image=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["builder"]["image_id"])' "$kernel/sources.lock.json")
container=(podman run --rm --interactive --pull=never --platform linux/amd64 --network none
    --volume "$kernel:/work:ro" --volume "$output:/zfs-work"
    --env "OPENZFS_SOURCE_COMMIT=$source_commit")

"${container[@]}" "$image" /bin/bash -s <<'BUILD' 2>&1 | tee "$output/build.log"
set -euo pipefail
cd /zfs-work
kit=/work/baseline-thin-out/dist
platform=/work/source/kernel_platform
kobj="$PWD/kernel-out"
mkdir -p "$kobj" module-build
tar -xzf "$kit/modules_prepare_outdir.tar.gz" -C "$kobj"
cp "$kit/Module.symvers" "$kit/vmlinux" "$kobj/"
cmp "$kit/kernel.config" "$kobj/.config"
release=$(cat "$kit/kernel.release")
grep -Fx "#define UTS_RELEASE \"$release\"" "$kobj/include/generated/utsrelease.h"

export PATH="$platform/prebuilts/clang/host/linux-x86/clang-r487747c/bin:$platform/prebuilts/kernel-build-tools/linux-x86/bin:$PATH"
export ARCH=arm64 LLVM=1 LLVM_IAS=1
export KERNEL_ARCH=arm64 KERNEL_CC=clang KERNEL_LD=ld.lld KERNEL_LLVM=1 KERNEL_CROSS_COMPILE=
export TEST_JOBS=8 LC_ALL=C
clang --version | sed -n '1p'
cd module-build
CC=gcc ../openzfs-source/configure --build=x86_64-pc-linux-gnu --host=aarch64-linux-gnu \
    --with-config=kernel --with-linux="$platform/common" --with-linux-obj="$kobj"
if grep -E '^#define HAVE_(SSE|AVX)' zfs_config.h; then
    echo 'Unexpected x86 SIMD configuration for an ARM64 module.' >&2
    exit 1
fi
make -C module -j8
BUILD

"${container[@]}" "$image" /bin/bash -s < "$script_dir/verify-openzfs.sh" 2>&1 | tee "$output/verify.log"
