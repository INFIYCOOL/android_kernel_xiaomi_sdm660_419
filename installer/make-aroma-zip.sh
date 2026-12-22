#!/usr/bin/env bash
# Build an Aroma-based flashable zip (CPU/GPU OC, UC, UV/OV, zram size,
# EAS energy model) for Tulip from a normal Image.gz-dtb.
#
#   installer/make-aroma-zip.sh -i out/arch/arm64/boot/Image.gz-dtb \
#       -o kernel-aroma.zip -n "SanKernel BakaSU+SUSFS v1.1" [-b base.zip]
#       [-d "whyred" -D "Redmi Note 5 Pro (Whyred)"]
#
# An Image.gz-dtb with two appended DTBs (the combined tulip + whyred kernel)
# produces one zip for both phones; the device gate then accepts tulip, twolip,
# whyred and bouquet, and every Aroma patch is applied to both DTBs.
#
# -d switches the device gate and the AnyKernel device list to the given
# codename(s); without it the zip is built for tulip/twolip. Every zip also
# accepts $EXTRA_DEVICES (bouquet) on top of its own codenames.
#
# The Aroma binary, theme, fonts and the aarch32 fdtput come from San-Kernel's
# public Veil Tulip release (pinned by sha256 below), so no binary blobs live
# in this repo. Our own anykernel.sh replaces his, and his splash/branding is
# dropped. Needs: bash, curl (unless -b), unzip, zip, python3, sha256sum.
set -euo pipefail

BASE_URL="https://github.com/user-why-red/san_kernel_releases/releases/download/veil-r1.1.104/San-Kernel-Veil-R1.1.104-Tulip.zip"
BASE_SHA256="95bfe4ec1406d43ae099e8d75017eb6cc938636f9f99a83e420c038e18ccd99e"

# Optional installer engine (-E ani): AROMA-Next-Installer (Apache-2.0, Miustone),
# a fork of Aroma with the same aroma-config language. Only the engine, themes and
# fonts come from it; the flash step stays our AnyKernel3 backend and the zram size
# still goes to the kernel command line. Pinned release, so nothing else is fetched.
ANI_URL="https://github.com/Miustone/AROMA-Next-Installer/releases/download/V26.12-RC7/AROMA-Next-Installer.zip"
ANI_SHA256="dec8080ec738758422dd5e5f8af1f2d0581f247b57f00ef38f531c73f1fa399e"

here=$(cd "$(dirname "$0")" && pwd)
img="" out="" name="" ver="" base="" dev="" devname="" engine="aroma" ani_zip=""
while getopts "i:o:n:v:b:d:D:E:A:" o; do
  case $o in
    i) img=$OPTARG;; o) out=$OPTARG;; n) name=$OPTARG;; v) ver=$OPTARG;; b) base=$OPTARG;;
    d) dev=$OPTARG;; D) devname=$OPTARG;; E) engine=$OPTARG;; A) ani_zip=$OPTARG;;
    *) echo "usage: $0 -i Image.gz-dtb -o out.zip -n name [-v version] [-b base.zip] [-d codenames] [-D display-name] [-E aroma|ani [-A ani.zip]]" >&2; exit 2;;
  esac
done
case "$engine" in aroma|ani) ;; *) echo "-E must be aroma or ani" >&2; exit 2;; esac
[ -f "${img:-}" ] && [ -n "${out:-}" ] && [ -n "${name:-}" ] || { echo "need -i (existing file), -o and -n" >&2; exit 2; }
ver=${ver:-$name}
# these end up inside sed replacement text and Aroma/edify strings
for v in "$name" "$ver"; do
  case "$v" in *[\"\\\&\|\$\`]*) echo "name/version must not contain \" \\ & | \$ \`" >&2; exit 2;; esac
done

# Codenames that may flash every zip, in addition to the build's own devices.
EXTRA_DEVICES=${EXTRA_DEVICES-bouquet}

# codenames end up in a shell word list and in anykernel.sh; keep them plain
for t in $dev $EXTRA_DEVICES; do
  case "$t" in *[!A-Za-z0-9_-]*|"") echo "bad device codename: $t" >&2; exit 2;; esac
done
case "$devname" in *[\"\\\&\|\$\`]*|*$'\n'*) echo "-D must not contain \" \\ & | \$ \` or newlines" >&2; exit 2;; esac

work=$(mktemp -d); trap 'rm -rf "$work"' EXIT

if [ -z "$base" ]; then
  base=$work/base.zip
  curl -fsSL --retry 3 -o "$base" "$BASE_URL"
fi
echo "$BASE_SHA256  $base" | sha256sum -c - >/dev/null || { echo "base zip sha256 mismatch" >&2; exit 1; }

mkdir "$work/base" "$work/zip"
unzip -q "$base" -d "$work/base"
B=$work/base
Z=$work/zip

# What we take from the base zip: installer frontend, aroma resources, tools.
mkdir -p "$Z/META-INF/com/google/android" "$Z/tools"
cp -a "$B/META-INF/com/google/android/"{update-binary,update-binary-installer,updater-script,aroma,aroma-config} \
      "$Z/META-INF/com/google/android/"
cp -a "$B/tools/." "$Z/tools/"
cp -a "$B/fdt_patches" "$Z/fdt_patches"
chmod 755 "$Z/META-INF/com/google/android/update-binary" "$Z/META-INF/com/google/android/update-binary-installer"

# -E ani: swap the Aroma engine for AROMA-Next. update-binary becomes its
# dispatcher (arm64/arm32 static binaries, volume-key fallback when the display
# cannot start), and its themes and fonts replace San's. Our update-binary-installer
# (the AnyKernel3 backend), aroma-config and the English/Indonesian language files stay.
if [ "$engine" = ani ]; then
  ani=${ani_zip:-$work/ani.zip}
  [ -f "$ani" ] || curl -fsSL --retry 3 -o "$ani" "$ANI_URL"
  echo "$ANI_SHA256  $ani" | sha256sum -c - >/dev/null || { echo "AROMA-Next zip sha256 mismatch" >&2; exit 1; }
  mkdir "$work/ani"
  unzip -q "$ani" -d "$work/ani"
  A=$work/ani/META-INF/com/google/android
  D=$Z/META-INF/com/google/android
  cp -a "$A/update-binary" "$D/update-binary"
  rm -rf "$D/bin"; cp -a "$A/bin" "$D/bin"
  chmod 755 "$D/update-binary" "$D"/bin/*
  for d in themes ttf sounds; do
    rm -rf "$D/aroma/$d"
    cp -a "$A/aroma/$d" "$D/aroma/$d"
  done
  cp -a "$A"/aroma/langs/*.lang.json "$D/aroma/langs/"
  cp "$A/aroma/license.txt" "$Z/LICENSE-AROMA.txt"
  cp "$here/ANI-LICENSE.txt" "$Z/LICENSE-AROMA-Next.txt"
fi

# Split Image.gz-dtb into Image.gz + kernel.dtb (+ kernel.dtb.2). gzip stops at
# its own trailer; whatever follows is the appended DTB data: one blob for a
# single-board kernel, two for the combined tulip + whyred kernel. The installer
# patches each blob on its own and appends them again in the same order.
split_image() {
python3 - "$1" "$2" <<'PY'
import sys, zlib, struct, os
src, dst = sys.argv[1], sys.argv[2]
os.makedirs(dst, exist_ok=True)
d = open(src, 'rb').read()
o = zlib.decompressobj(16 + zlib.MAX_WBITS)
o.decompress(d)
tail = o.unused_data
blobs = []
rest = tail
while rest:
    if len(rest) < 40 or rest[:4] != b'\xd0\x0d\xfe\xed':
        sys.exit("appended data is not a clean run of DTBs (is this really an Image.gz-dtb?)")
    n = struct.unpack('>I', rest[4:8])[0]
    if n > len(rest):
        sys.exit("truncated DTB in the appended data")
    blobs.append(rest[:n])
    rest = rest[n:]
if not blobs:
    sys.exit("no appended DTB after the gzip stream (is this really an Image.gz-dtb?)")
if len(blobs) > 2:
    sys.exit("%d appended DTBs: only 1 (single board) or 2 (tulip + whyred) are supported" % len(blobs))
open(dst + '/Image.gz', 'wb').write(d[:len(d) - len(tail)])
open(dst + '/kernel.dtb', 'wb').write(blobs[0])
if len(blobs) == 2:
    open(dst + '/kernel.dtb.2', 'wb').write(blobs[1])
    print("combined kernel: 2 DTBs appended (%d + %d bytes)" % (len(blobs[0]), len(blobs[1])))
PY
}
split_image "$img" "$Z"
if [ -f "$Z/kernel.dtb.2" ]; then
  dev=${dev:-tulip twolip whyred}
  devname=${devname:-Redmi Note 6 Pro / Note 5 Pro (Tulip + Whyred)}
fi

# anykernel.sh from this repo
sed -e "s|@KERNEL_STRING@|$name|" "$here/anykernel.sh" > "$Z/anykernel.sh"

# Aroma: our identity, no San splash art / branding
cfg=$Z/META-INF/com/google/android/aroma-config
sed -i \
  -e "s|^ini_set(\"kernel_name\".*|ini_set(\"kernel_name\",             \"$name\");|" \
  -e "s|^ini_set(\"kernel_version\".*|ini_set(\"kernel_version\",          \"$ver\");|" \
  -e "s|^ini_set(\"kernel_author\".*|ini_set(\"kernel_author\",           \"INFIYOP\");|" \
  -e "s|^ini_set(\"kernel_date\".*|ini_set(\"kernel_date\",             \"$(date -u +%Y.%m.%d)\");|" \
  -e '/splash(/d' -e '/setvar("random_num"/d' "$cfg"
if [ "$engine" = ani ]; then
  # AROMA-Next has no "default" theme and no pixel font; use its own (same calls as its sample config)
  sed -i \
    -e 's|^fontresload("0".*|fontresload("0", "ttf/GoogleSans-Regular.ttf;ttf/Roboto-Regular.ttf;", "12");|' \
    -e 's|^fontresload("1".*|fontresload("1", "ttf/GoogleSans-Regular.ttf;ttf/Roboto-Regular.ttf;", "14");|' \
    -e 's|^theme("default");|theme("amoled");|' "$cfg"
  grep -q '^theme("amoled");' "$cfg" && grep -q 'GoogleSans' "$cfg" || { echo "theme/font lines not found in aroma-config" >&2; exit 1; }
fi
# zram labels. An explicit choice (1-6 GB) is honoured exactly as chosen: the
# kernel's half-of-RAM limit only applies to the default ("Reset"), so the plain
# size labels must not talk about half of RAM. San's "Recommended/Overkill" tags
# are dropped, and ram_gb.sh (below) lets the menu show the RAM class of the phone
# being flashed (3, 4 or 6 GB models) and flag only the sizes that are really more
# than half of it: 3 GB phone: 2-6 GB, 4 GB phone: 3-6 GB, 6 GB phone: 4-6 GB.
sed -i \
  -e 's|^\([[:space:]]*setvar("s_zram_s1",[[:space:]]*\)".*|\1"1GB");|' \
  -e 's|^\([[:space:]]*setvar("s_zram_s2",[[:space:]]*\)".*|\1"2GB");|' \
  -e 's|^\([[:space:]]*setvar("s_zram_s3",[[:space:]]*\)".*|\1"3GB");|' \
  -e 's|^\([[:space:]]*setvar("s_zram_s4",[[:space:]]*\)".*|\1"4GB");|' \
  -e 's|^\([[:space:]]*setvar("s_zram_s5",[[:space:]]*\)".*|\1"5GB");|' \
  -e 's|^\([[:space:]]*setvar("s_zram_s6",[[:space:]]*\)".*|\1"6GB");|' \
  -e 's|^\([[:space:]]*setvar("s_zram_s7",[[:space:]]*\)".*|\1"Reset (Kernel default: 2GB, or half of this phone RAM if less)");|' \
  "$cfg"

# ram_gb.sh exits with this phone's RAM class in whole GB, plus 10 (so the
# value is always two digits and compares the same as text or as a number).
# Same convention as is_tulip.sh / random_num.sh (Aroma reads resexec's exit
# status). The exact MemTotal is a little below the marketed size (a 3 GB phone
# shows about 2.8 GB, 4 GB about 3.7, 6 GB about 5.6), so it is rounded UP to
# the marketed class; the Rn6P / Rn5P come in 3, 4 and 6 GB.
cat > "$Z/META-INF/com/google/android/aroma/ram_gb.sh" <<'EOF'
#!/sbin/sh
kb=$(grep '^MemTotal:' /proc/meminfo | tr -s ' ' | cut -d' ' -f2)
g=$(( (${kb:-0} + 1048575) / 1048576 ))
[ "$g" -gt 80 ] && g=80
exit $((g + 10))
EOF
chmod 755 "$Z/META-INF/com/google/android/aroma/ram_gb.sh"
python3 - "$cfg" <<'PYEOF'
import sys
p = sys.argv[1]
s = open(p).read()
marker = "\n# Zram\n"
if s.count(marker) != 1:
    sys.exit("zram marker not found exactly once in aroma-config")
def half(g):
    return ("%dGB" % (g // 2)) if g % 2 == 0 else ("%d.5GB" % (g // 2))
# ram_code = RAM class in GB + 10 (see ram_gb.sh). Aroma has no arithmetic, so
# the classes 1..16 GB are matched one by one with "==". Anything else leaves
# zram_known at 0 and the menu keeps plain labels.
snip = 'setvar("ram_code", resexec("ram_gb.sh"));\n'
snip += 'setvar("zram_known", "0");\n'
snip += 'setvar("ram_txt", "?");\n'
snip += 'setvar("half_txt", "?");\n'
# Which size starts selected: 1GB until the RAM class is known, then the
# Recommended one (set below). Flags are the "selected" argument of the items.
snip += 'setvar("zdef_1", "1");\n'
for n in range(2, 8):
    snip += 'setvar("zdef_%d", "0");\n' % n
for g in range(1, 17):
    snip += ('if cmp(getvar("ram_code"), "==", "%d") then\n'
             '  setvar("zram_known", "1");\n'
             '  setvar("ram_txt", "%d");\n'
             '  setvar("half_txt", "%s");\n'
             'endif;\n') % (g + 10, g, half(g))
snip += 'if cmp(getvar("zram_known"), "==", "1") then\n'
snip += ('  setvar("s_zram_note", getvar("s_zram_note") + "\\n\\nThis phone has " + getvar("ram_txt") + "GB RAM, so half of it is " + getvar("half_txt") + ". Sizes above that are marked and may lag. The best size for this phone is tagged Recommended.");\n')
# Reset = kernel default: 2 GB, but never more than half of RAM (only matters on 3 GB).
snip += ('  setvar("s_zram_s7", "Reset (Kernel default: 2GB, limited to half of your " + getvar("ram_txt") + "GB RAM = " + getvar("half_txt") + ")");\n'
         '  if cmp(getvar("ram_code"), ">=", "14") then\n'
         '    setvar("s_zram_s7", "Reset (Kernel default: 2GB)");\n'
         '  endif;\n')
# An explicit size is always allowed, only flagged when it is more than half of
# this phone's RAM, i.e. 2*n > RAM class in GB (ram_code < 2*n + 10).
for n in range(2, 7):
    snip += ('  if cmp(getvar("ram_code"), "<", "%d") then\n'
             '    setvar("s_zram_s%d", "%dGB (More than half of your " + getvar("ram_txt") + "GB RAM, may lag)");\n'
             '  endif;\n') % (2 * n + 10, n, n)
# Best size = half of this phone's RAM: the option that equals it when half is a
# whole number of GB (4 GB phone -> 2GB, 6 GB -> 3GB, 8 GB -> 4GB). When half is
# not whole (3 GB phone -> 1.5GB) no size matches, and "Reset" is the best choice
# because the kernel default (2GB) is capped at half of RAM, i.e. exactly 1.5GB.
for g in range(2, 17):
    if g % 2 == 0:
        n = g // 2
        if n > 6:
            continue
        label = '"%dGB (Recommended: half of your %dGB RAM)"' % (n, g)
        var = 's_zram_s%d' % n
    else:
        label = '"Reset (Recommended: kernel default, capped at half of your %dGB RAM = %s)"' % (g, half(g))
        var = 's_zram_s7'
    zdef = var.replace('s_zram_s', 'zdef_')
    snip += ('  if cmp(getvar("ram_code"), "==", "%d") then\n'
             '    setvar("%s", %s);\n'
             '    setvar("zdef_1", "0");\n'
             '    setvar("%s", "1");\n'
             '  endif;\n') % (g + 10, var, label, zdef)
snip += 'endif;\n'
# The zram selectbox takes its per-item "selected" flag from the zdef_ variables.
import re
for n in range(1, 8):
    s, k = re.subn(r'(getvar\("s_zram_s%d"\), "", )[01]' % n, r'\1getvar("zdef_%d")' % n, s)
    if k != 1:
        sys.exit("zram selectbox item %d not found exactly once" % n)
open(p, "w").write(s.replace(marker, "\n" + snip + marker))
PYEOF

devname=${devname:-${dev:-Redmi Note 6 Pro (Tulip)}}
devs=${dev:-tulip twolip}
if [ -n "$EXTRA_DEVICES" ]; then
  case " $devs " in
    *" $EXTRA_DEVICES "*) ;;
    *) devs="$devs $EXTRA_DEVICES";;
  esac
fi

# Aroma calls resexec("is_tulip.sh"), so keep the file name and swap the gate.
cat > "$Z/META-INF/com/google/android/aroma/is_tulip.sh" <<EOF
#!/sbin/sh
for p in "ro.product.device" "ro.build.product" "ro.product.vendor.device" "ro.vendor.product.device"; do
    device="\$(getprop "\$p")"
    for want in $devs; do
        [ "\$device" = "\$want" ] && exit 0
    done
done

exit 1
EOF
chmod 755 "$Z/META-INF/com/google/android/aroma/is_tulip.sh"
sed -i -e "s|^ini_set(\"kernel_device\".*|ini_set(\"kernel_device\",           \"$devname\");|" \
       -e "s|Redmi Note 6 Pro (Tulip)|$devname|g" "$cfg"
python3 - "$Z/anykernel.sh" "$devs" <<'PY'
import re, sys

path, devs = sys.argv[1], sys.argv[2].split()
lines = open(path).read().split("\n")
names = ["device.name%d=%s" % (i + 1, d) for i, d in enumerate(devs)]
out, placed = [], False
for line in lines:
    if re.match(r"^device\.name\d+=", line):
        if not placed:
            out.extend(names)
            placed = True
        continue
    out.append(line)
if not placed:
    sys.exit("no device.name lines in anykernel.sh")
open(path, "w").write("\n".join(out))
PY

rm -f "$Z"/META-INF/com/google/android/aroma/splash*.png "$Z"/META-INF/com/google/android/aroma/random_num.sh
grep -q 'splash(' "$cfg" && { echo "splash lines survived" >&2; exit 1; }

cp "$B/LICENSE" "$Z/LICENSE" 2>/dev/null || true
cat > "$Z/README.txt" <<EOF
$name
Installer flow and fdt patches: San-Kernel by @user_why_red (thanks Panda Kernel).
AROMA Installer by amarullz. AnyKernel3 by osm0sis.
EOF
if [ "$engine" = ani ]; then
  echo "Installer engine: AROMA-Next-Installer by Miustone (Apache-2.0), see LICENSE-AROMA-Next.txt." >> "$Z/README.txt"
fi

mkdir -p "$(dirname "$out")"
out_abs=$(cd "$(dirname "$out")" && pwd)/$(basename "$out")
rm -f "$out_abs"
(cd "$Z" && zip -qr9 "$out_abs" .)
unzip -tq "$out_abs" >/dev/null
echo "built $out_abs ($(du -h "$out_abs" | cut -f1))"
