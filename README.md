# OpenZFS for the Galaxy S24 Ultra

OpenZFS 2.4.5 kernel modules for the `SM-S928B` (`e3q`) ThinLTO kernel on firmware `S928BXXS6EZK1`. This build uses the exact configuration, `Module.symvers`, and `vmlinux` from the [S24 Ultra kernel project](https://github.com/SM-S928B/s24u-kernel). Check `BUILD.txt` inside the release archive for the matching boot image SHA-256 and compiler.

## Load on the phone

Boot the matching ThinLTO image and extract the release ZIP. From a root shell in the directory containing the files, load the modules in order.

```sh
insmod ./spl.ko && insmod ./zfs.ko
cat /proc/modules | grep -E '^(spl|zfs) '
grep -w zfs /proc/filesystems
```

If loading fails, capture `dmesg` right after the error. Use the boot image checksum in `BUILD.txt` to identify the matching build, since multiple kernel builds can share the same `uname -r`. The `zfs` and `zpool` userspace programs are separate.

## Build in Lima

Run this in the Linux guest with the prepared ThinLTO kernel workspace, its pinned Podman builder image, and the upstream release tarball. The verifier checks ARM64 ELF, module version and license metadata, BTF, vermagic, and the CRCs of imported symbols. The archive and raw modules are written to `out/dist` in this example.

```sh
bash build-openzfs.sh ~/s24u-kernel-build ~/zfs-2.4.5.tar.gz out
```

The source archive is the unmodified `zfs-2.4.5.tar.gz` from the [OpenZFS 2.4.5 release](https://github.com/openzfs/zfs/releases/tag/zfs-2.4.5). The release source asset includes the upstream license files and notices.
