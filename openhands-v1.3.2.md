# OpenHands brief: `v1.3.2` (zram menu fix + no stack protector), KazeSU main

## Source
Three small mboxes, applied in this order with `git am` (all checked to apply cleanly, in this order, on both trees; if any fails, stop and report):
1. `zram-ramclass.mbox`  (installer only: zram menu uses the phone's RAM class)
2. `nostackprot.mbox`    (3 defconfig lines: `# CONFIG_STACKPROTECTOR is not set` in bouquet/tulip/whyred perf defconfigs)
3. `copy-page-zram.mbox` (2 one-line mainline patches: zram and zsmalloc use `copy_page()` for full-page copies; ~10% faster per page on arm)

`zram-lz4-default.mbox` is OPTIONAL: do NOT apply it unless the owner says so (it switches the default zram compressor from zstd to lz4).

- KazeSU main: start from branch `v1.3.1-kazesu` (`fc14ecb6`, the 1.3.1 source incl. the banner commit), new branch `v1.3.2-kazesu`, tag `v1.3.2`.
- BakaSU alternate: start from branch `v1.3.1-bakasu` (`acc82468`), new branch `v1.3.2-bakasu`, same three mboxes.
Do not move any existing tag.

## Build
Unchanged from 1.3.1: Neutron clang, full LTO + Polly, -O3. If LTO or Polly fails, stop and report the exact error. Same zip sets as 1.3.1 (KazeSU: bouquet root/noroot/log/log-noroot + tulip + whyred; BakaSU: bouquet, bouquet-log, tulip, whyred), version string 1.3.2.

## Checks (hard failures, paste output)
1. `.config` has `# CONFIG_STACKPROTECTOR is not set` and no `CONFIG_STACKPROTECTOR_STRONG`; still `CONFIG_LTO_CLANG_FULL=y`, `CONFIG_POLLY_CLANG=y`.
2. `llvm-nm vmlinux | grep -c __stack_chk` is 0 (report the number).
3. Every zip: `META-INF/com/google/android/aroma/ram_gb.sh` exists, `ram_half.sh` does NOT; aroma-config contains `resexec("ram_gb.sh")`.
4. Run on the build host: `sh -n ram_gb.sh`; feed it fake MemTotal values (2930000, 3880000, 5870000 kB) and report the exit codes. Expected 13, 14, 16.
5. `llvm-objdump -dr` of `mm/zsmalloc.o` and `drivers/block/zram/zram_drv.o` each reference `copy_page` (expected 1 each).
6. All checks from the 1.3.1 brief still pass (board ids, DTB count, fdt patches, KSU configs: KazeSU manual hook + no SUSFS, BakaSU SUSFS v2.4.0).

## Publish
GitHub **PRE-RELEASE** `v1.3.2`, KazeSU zips first. Not "latest". Notes: take the 1.3.1 notes, change the version, add:
- "zram menu now shows this phone's RAM class (3/4/6 GB) and marks only sizes above half of it (3 GB phone: 2-6 GB, 4 GB: 3-6 GB, 6 GB: 4-6 GB)."
- "zram and zsmalloc use the optimized arm64 copy_page for full-page copies."
- "Kernel built without the stack protector (smaller and slightly faster; a kernel stack overflow is no longer caught at function return)."
- Tested table: not booted yet. No speed numbers, none were measured.
Also check `v1.3.1`: if it is marked as a normal (non-pre-) release, tell the owner and do not change it without his OK.

## Report back
Per-zip result, outputs of the five checks, checksums, any exact errors.
