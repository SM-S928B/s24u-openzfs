# OpenZFS for the Galaxy S24 Ultra

OpenZFS kernel modules for the `SM-S928B` (`e3q`) ThinLTO kernel on firmware `S928BXXS6EZK1`. This build uses the exact configuration, `Module.symvers`, and `vmlinux` from the [S24 Ultra kernel project](https://github.com/SM-S928B/s24u-kernel). Check `BUILD.txt` inside the release archive for the matching boot image SHA-256 and compiler.

The `openzfs/` submodule is pinned to upstream development commit `f361ce7` (`2.4.99-1`), which fixes a kernel panic in the ARM SHA-2 self-test under kCFI. Use this commit's build for testing on the S24 Ultra. [Upstream fix](https://github.com/openzfs/zfs/commit/f361ce7ca9bbc8327573c35f7f527f035ee3386f)

## Load on the phone

Boot the matching ThinLTO image and extract the release ZIP. From a root shell in the directory containing the files, load the modules in order.

```sh
insmod ./spl.ko && insmod ./zfs.ko
cat /proc/modules | grep -E '^(spl|zfs) '
grep -w zfs /proc/filesystems
```

If loading fails, capture `dmesg` right after the error. Use the boot image checksum in `BUILD.txt` to identify the matching build, since multiple kernel builds can share the same `uname -r`. The `zfs` and `zpool` userspace programs are separate.

## Build in Lima

Run this from the repository checkout in the Linux guest with the prepared ThinLTO kernel workspace and its pinned Podman builder image. The build copies the pinned checkout into the output directory and runs upstream `autogen.sh` there. The verifier checks ARM64 ELF, module version and license metadata, BTF, vermagic, and the CRCs of imported symbols. The ZIP and raw modules are written to `out/dist` in this example.

```sh
sudo apt install autoconf automake libtool pkg-config
git submodule update --init
bash build-openzfs.sh ~/s24u-kernel-build out
```
