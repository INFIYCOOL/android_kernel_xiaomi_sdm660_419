/* SPDX-License-Identifier: GPL-2.0 */
/*
 * Runtime board selection for the combined tulip + whyred kernel.
 *
 * Both boards are built into one image (CONFIG_MACH_XIAOMI_TULIP=y and
 * CONFIG_MACH_XIAOMI_WHYRED=y) and carry their own appended DTB; the boot
 * loader picks the DTB by qcom,board-id, and xiaomi_board_init() derives
 * the board from the DTB it picked.  Code that used to be selected with
 * #ifdef CONFIG_MACH_XIAOMI_{TULIP,WHYRED} asks board_is_*() instead.
 *
 * A kernel built for a single board keeps compile-time constants, so the
 * other branch is optimised away exactly as before.
 */
#ifndef _LINUX_XIAOMI_BOARD_H
#define _LINUX_XIAOMI_BOARD_H

#include <linux/kconfig.h>
#include <linux/types.h>

#define XIAOMI_HAS_TULIP	IS_ENABLED(CONFIG_MACH_XIAOMI_TULIP)
#define XIAOMI_HAS_WHYRED	IS_ENABLED(CONFIG_MACH_XIAOMI_WHYRED)

#if XIAOMI_HAS_TULIP && XIAOMI_HAS_WHYRED
extern bool xiaomi_board_is_tulip;
extern bool xiaomi_board_is_whyred;
static inline bool board_is_tulip(void)  { return xiaomi_board_is_tulip; }
static inline bool board_is_whyred(void) { return xiaomi_board_is_whyred; }
#else
static inline bool board_is_tulip(void)  { return XIAOMI_HAS_TULIP; }
static inline bool board_is_whyred(void) { return XIAOMI_HAS_WHYRED; }
#endif

#endif /* _LINUX_XIAOMI_BOARD_H */
