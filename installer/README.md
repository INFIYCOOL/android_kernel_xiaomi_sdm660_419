# Aroma installer (Tulip)

`make-aroma-zip.sh` turns a normal `Image.gz-dtb` into a second flashable zip
with a touch menu for the options this kernel already has built in:

| Menu option | What it does | Mechanism |
|---|---|---|
| CPU OC 2.2 / 2.4 GHz | `overclock.cpu=1/2` | kernel cmdline (`init/main.c`, `clk-cpu-osm-660.c`) |
| GPU OC 630 MHz | `overclock.gpu=1` | cmdline, `qcom,gpu-pwrlevel-binsoc` in the dtb |
| CPU UC 1.4 / 1.8 GHz | `underclock.cpu=1/2` | cmdline |
| zram size 1-6 GB | `zram.resize=N` | cmdline; honoured as chosen. Without it the default is 2 GB, limited to half of RAM |
| UV / OV per cluster | `qcom,custom-voltage-reduce/increase` | dtb patch (fdtput) |
| EAS energy model | 1 = built-in CAF table (default, no change); 2-4 = kdrag0n / hypeartist | dtb patch |

Every screen that is skipped means "no change", and the cmdline switches are
rewritten on every flash, so flashing again with "No" clears an earlier choice.

Notes
- The dtb patches need the DTB split from the kernel; the script does that
  by cutting `Image.gz-dtb` at the end of the gzip stream and refuses if more
  than one DTB is appended.
- Aroma binary, theme and the fdtput tool come from San-Kernel's public Veil
  Tulip release, pinned by sha256 in the script. Use `-b <zip>` offline.
- With Hyper (2.4 GHz) keep the CAF energy model: the alternative tables stop
  at 1.8-2.2 GHz.
- Aroma flow and fdt patches: San-Kernel (@user_why_red). AROMA Installer:
  amarullz. AnyKernel3: osm0sis.

## Bouquet: one kernel for tulip and whyred

The `bouquet-perf_defconfig` kernel is a single `Image.gz` built with both `CONFIG_MACH_XIAOMI_TULIP` and
`CONFIG_MACH_XIAOMI_WHYRED`. The board-specific camera, charger, fuel-gauge, display and LED code is chosen at
runtime (`board_is_tulip()` / `board_is_whyred()`, `include/linux/xiaomi_board.h`), based on the model string of the
device tree the boot loader picked. Two DTBs are appended (`sdm636-mtp-whyred.dtb`, `sdm636-mtp-tulip.dtb`); the boot
loader chooses by `qcom,board-id`.

`make-aroma-zip.sh` detects an `Image.gz-dtb` with two appended DTBs and ships them as `kernel.dtb` and
`kernel.dtb.2`. `anykernel.sh` applies every Aroma patch (energy model, UV/OV) to both and appends both again. The
device gate accepts tulip, twolip, whyred and bouquet. Nothing in the zip needs to know which phone it is.

### zram labels in the Aroma menu
The size options (1-6 GB) are applied exactly as chosen. Only the "Reset" option keeps the kernel default (2 GB, limited to half of the phone's RAM). At flash time `ram_gb.sh` reads the phone's RAM class (the Rn6P and Rn5P come with 3, 4 or 6 GB; usable RAM is a little below the marketed size, so it is rounded up). The zram screen then says how much RAM the phone has and tags only the sizes above half of it "may lag": 2-6 GB on a 3 GB phone, 3-6 GB on a 4 GB phone, 4-6 GB on a 6 GB phone. The best size is tagged "Recommended" and starts selected (you can still pick any size): half of the phone's RAM when that is a whole number of GB (4 GB phone: 2GB, 6 GB phone: 3GB), and the "Reset" entry on a 3 GB phone, where the kernel default is capped at exactly half (1.5GB). If the RAM class cannot be read, the plain labels are used.

## Optional engine: AROMA-Next (`-E ani`)

`make-aroma-zip.sh -E ani ...` builds the same zip on the AROMA-Next-Installer engine (Miustone, Apache-2.0, pinned release V26.12-RC7 by sha256) instead of the 2013 Aroma binary. The menus, `ram_gb.sh`, the device gate and our AnyKernel3 backend (`update-binary-installer`, `anykernel.sh`) are unchanged, so every option still ends up as a kernel command line argument in the boot image. The engine brings static arm64 and arm32 binaries, six themes and, when the recovery display cannot start, a volume-key menu. `-A <zip>` uses a local copy of the engine zip (the sha256 is still checked). The default stays the Aroma build until the AROMA-Next zip has been flashed on a real tulip and whyred recovery.
