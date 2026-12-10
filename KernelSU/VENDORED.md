# Vendored KazeSU (kernel side only)

Source: https://github.com/KazeSU/KazeSU  commit 6b9209f5d76b38c5f91ac28fa151c9736ec0da09
("feat: port SUSFS guard LKM loader and autoload"), 4422 commits at that point.

Only `kernel/` and `uapi/` are included. Removed: `kernel/susfs` (the SUSFS
loadable module; needs CONFIG_MODULES, which this kernel does not enable),
`kernel/build-all*.sh`, `kernel/setup.sh`.

Local changes for the 4.19 (sdm660) tree, all in `kernel/`:
- Kbuild: version pinned (no git/curl lookups at build time).
- selinux/*: BakaSU's 4.19-compatible policydb/avtab layer replaces KazeSU's
  6.x-only sepolicy code (+ compat/backport/hashtable.h).
- infra/file_wrapper.c, infra/seccomp_cache.c, policy/app_profile.c,
  infra/su_mount_ns.c, sulog/event.c, core/init.c, hook/lsm_hooks.c:
  version guards for APIs missing on 4.19.
- extension/cpu_spoof.c: vDSO/CPU spoof disabled (<5.10).
- feature/sucompat.c: syscall-table handlers only with tracepoint hook.

The kernel is built with CONFIG_KSU_MANUAL_HOOK=y; the call sites live in
fs/exec.c, fs/open.c, fs/stat.c and kernel/reboot.c.

Version: pinned to commit count 4060 (tag v1.0.1, the released manager) =>
KSU_VERSION 35056. uapi/*.h are byte-identical between v1.0.1 and the vendored
commit 6b9209f5. The pinned manager signature is KazeSU's release key
(Kbuild: KSU_EXPECTED_SIZE/HASH), package com.kazesu.manager.
