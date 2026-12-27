Samsung Galaxy A14 5G (SM-A146U) Kernel Source

This repository contains the Linux kernel source for the Samsung Galaxy A14 5G (SM-A146U).

Device Information

- Device: Samsung Galaxy A14 5G
- Model: SM-A146U
- Kernel version: 6.6-127
- Architecture: ARM64

Repository Structure

- "kernel/" – Main kernel source
- "kernel-6.6/" – Kernel source directory
- "vendor/" – Vendor-specific source files
- "build_kernel.sh" – Kernel build script

Building

The GitHub Actions workflow supports KernelSU-Next, FinaSU, SukiSU-Nova,
KazeSU, and BakaSU as built-in root integrations. Select one flavor or `all`
from **Actions → Build SM-A146U kernel**. Configuration is generated from this
repository's `gki_defconfig`, `mediatek-bazel_defconfig`, and SM-A146U device
module overlays; no SM-A146P configuration is used.

The workflow can generate and validate `.config` without compiling, optionally
upload a build manifest, or build a flashable AnyKernel ZIP. Its feature
controls include Droidspaces, ZRAM writeback, IPv6 NAT/ipset, IPv4 TTL and
IPv6 hoplimit targets, optional memory/storage/network/debugging configuration,
ThinLTO, and Balanced/Performance/None performance profiles. The SM-A146U
Balanced profile enables KSM, Performance disables scheduler statistics, and
None leaves those profile settings at their baseline values. The BETTER-OFF
checkboxes enable their respective Kconfig groups; when unchecked, they
preserve the SM-A146U baseline. Droidspaces applies an SM-A146U-verified
Android KABI adjustment and fails if the source no longer matches.

Release mode `workflow` uploads artifacts without publishing a release.
`prerelease` and `stable` publish GitHub Releases and require a matching custom
semantic version tag. A direct stock `boot.img` or `boot.img.lz4` URL can also
be supplied to repack `boot.img` and an Odin `boot.tar`.

For a local build, install the kernel build dependencies and provide the AOSP
Clang r510928 toolchain:

```sh
CLANG_DIR="$HOME/clang" KSU=next bash scripts/build_kernel.sh
CLANG_DIR="$HOME/clang" KSU=finasu bash scripts/build_kernel.sh
```

Use `KSU=sukisu`, `kazesu`, or `bakasu` for the remaining flavors.
Configuration and build outputs are written to `out/dist/`; the original
defconfig and overlay files are not modified. SUSFS and NoMount are excluded
from this phase.

Validation status

- All five root build jobs succeeded in CI run `52133293495`; each generated
  AnyKernel ZIP passed the builder's integrity check. The fixed artifact
  download-and-integrity job then passed in run `52136891686`.
- The KernelSU-Next build job in run `52135544007` compiled with Droidspaces,
  every supported feature enabled, ThinLTO, expanded BETTER-OFF profiles, and
  the Performance profile. Its downloaded `.config` and manifest confirmed the
  expected Kconfig symbols, selected options, manager commit, and kernel
  release.
- Config-only run `52133361145` generated and uploaded `.config` and the build
  manifest without compiling or packaging. The downloaded files confirmed the
  selected built-in root and enabled feature symbols.
- Automated tests cover configuration profiles and feature dependencies,
  manager-version resolution, release-tag validation, and mocked repacking of
  both stock boot image suffixes (`.img` and `.img.lz4`).
- No unsupported root flavor was identified. SUSFS and NoMount remain
  intentionally unsupported in Phase 1. A real stock boot image was not
  supplied, so device-image repacking and booting are not verified. Stable and
  prerelease publication were not exercised because they create live releases.

Disclaimer

This source is provided for development and educational purposes. Use at your own risk.

Credits

- Samsung
- MediaTek
- Linux Kernel developers

---

Maintained by MAJESTY.
