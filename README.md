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

Disclaimer

This source is provided for development and educational purposes. Use at your own risk.

Credits

- Samsung
- MediaTek
- Linux Kernel developers

---

Maintained by MAJESTY.
