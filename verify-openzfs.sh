#!/bin/bash
set -euo pipefail
cd /zfs-work
kit=/work/baseline-thin-out/dist
platform=/work/source/kernel_platform
export PATH="$platform/prebuilts/clang/host/linux-x86/clang-r487747c/bin:$PATH"
export LC_ALL=C
mkdir -p dist
expected_magic="$(cat "$kit/kernel.release") SMP preempt mod_unload modversions aarch64"
expected_version=$(awk '$1 == "Version:" { version = $2 } $1 == "Release:" { release = $2 } END { print version "-" release }' openzfs-source/META)
bundle="openzfs-$expected_version-${OPENZFS_SOURCE_COMMIT:0:7}-s24u-thinlto.zip"
for module in spl zfs; do
    src="module-build/module/$module.ko"
    dst="dist/$module.ko"
    install -m 0644 "$src" "$dst"
    header=$(llvm-readelf -h "$dst")
    grep -E 'Type:.*REL' <<< "$header"
    grep -E 'Machine:.*AArch64' <<< "$header"
    llvm-readelf -SW "$dst" | grep -E '\] +\.BTF +'
    test "$(modinfo -F vermagic "$dst")" = "$expected_magic"
    test "$(modinfo -F version "$dst")" = "$expected_version"
    license=$(modinfo -F license "$dst")
    if [[ "$module" == spl ]]; then
        grep -Fxq GPL <<< "$license"
    else
        grep -Fxq CDDL <<< "$license"
    fi
    printf '%s licenses=%s depends=%s vermagic=%s\n' "$module" \
        "$(paste -sd, - <<< "$license")" "$(modinfo -F depends "$dst")" "$expected_magic"
    modprobe --show-modversions "$dst" > "$module.versions"
    llvm-nm --undefined-only --format=posix "$dst" > "$module.imports"
done
python3 - "$kit/Module.symvers" module-build/module/Module.symvers <<'PY'
import sys
from pathlib import Path

exports = {}
for table in sys.argv[1:]:
    for row in Path(table).read_text().splitlines():
        crc, name, provider, *_ = row.split()
        entry = (int(crc, 16), provider)
        if name in exports and exports[name] != entry:
            raise SystemExit(f"conflicting exports for {name}")
        exports[name] = entry

for module in ("spl", "zfs"):
    versions = {
        name: int(crc, 16)
        for crc, name in (row.split() for row in Path(module + ".versions").read_text().splitlines())
    }
    if "module_layout" not in versions:
        raise SystemExit(f"{module}: missing module_layout version")
    providers = set()
    for name, crc in versions.items():
        expected = exports.get(name)
        if expected is None or expected[0] != crc:
            raise SystemExit(f"{module}: invalid import CRC for {name}: {crc:#x}, expected {expected}")
        providers.add(expected[1])
    strong_undefined = {
        fields[0]
        for fields in (row.split() for row in Path(module + ".imports").read_text().splitlines())
        if len(fields) > 1 and fields[1] == "U"
    }
    missing = sorted(strong_undefined - versions.keys())
    if missing:
        raise SystemExit(f"{module}: imports missing a verified CRC: {', '.join(missing)}")
    print(f"{module}: {len(versions)} matching import CRCs. Providers: {', '.join(sorted(providers))}")
PY
(
    printf 'OpenZFS version: %s\nFirmware: S928BXXS6EZK1\nKernel build commit: 612a78b4c\n' "$expected_version"
    printf 'Kernel release: %s\n' "$(cat "$kit/kernel.release")"
    printf 'Compiler: %s\n' "$(clang --version | sed -n '1p')"
    printf 'OpenZFS source commit: %s\n' "$OPENZFS_SOURCE_COMMIT"
    printf 'Matching boot image SHA-256: %s\n' "$(awk '$2 == "boot-baseline-thin-unsigned.img" {print $1}' "$kit/SHA256SUMS")"
) > dist/BUILD.txt
(
    cd dist
    sha256sum spl.ko zfs.ko > SHA256SUMS
    zip -q -9 "$bundle" spl.ko zfs.ko SHA256SUMS BUILD.txt
    unzip -tq "$bundle"
    ls -lh
)
