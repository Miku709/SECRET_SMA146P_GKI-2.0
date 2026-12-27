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

The GitHub Actions workflow builds both SukiSU-Ultra and KernelSU-Next using
the AOSP Clang r510928 toolchain and the existing GKI 6.6 / MT6833 A14
configuration fragments. It uploads the kernel image, build configuration,
release metadata, AnyKernel3 ZIP, and build log for each variant.

To run either build locally, install the kernel build dependencies, provide the
same AOSP Clang toolchain, and run:

```sh
CLANG_DIR="$HOME/clang" ./scripts/build_ksu.sh sukisu
CLANG_DIR="$HOME/clang" ./scripts/build_ksu.sh next
```

Outputs are written to `out/<variant>/dist/`. The build enables the selected
root implementation and disables Samsung DEFEX in the generated build
configuration; the repository's defconfig and overlay files are not edited.

Disclaimer

This source is provided for development and educational purposes. Use at your own risk.

Credits

- Samsung
- MediaTek
- Linux Kernel developers

---

Maintained by MAJESTY.
