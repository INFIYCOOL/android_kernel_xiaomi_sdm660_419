#!/usr/bin/env bash
# Build an Aroma-based flashable zip (CPU/GPU OC, UC, UV/OV, zram size,
# EAS energy model) for Tulip from a normal Image.gz-dtb.
#
#   installer/make-aroma-zip.sh -i out/arch/arm64/boot/Image.gz-dtb \
#       -o kernel-aroma.zip -n "SanKernel BakaSU+SUSFS v1.1" [-b base.zip]
#       [-d "whyred" -D "Redmi Note 5 Pro (Whyred)"]
#
# -W <whyred Image.gz-dtb> makes a dual ("bouquet") zip: -i is then the tulip
# kernel and -W the whyred one. Both are shipped and anykernel.sh picks the
# right one at flash time from the hardware (see detect_hw there). The device
# gate accepts tulip, twolip, whyred and bouquet. Do not combine with -d.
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

here=$(cd "$(dirname "$0")" && pwd)
img="" out="" name="" ver="" base="" dev="" devname="" wimg=""
while getopts "i:o:n:v:b:d:D:W:" o; do
  case $o in
    i) img=$OPTARG;; o) out=$OPTARG;; n) name=$OPTARG;; v) ver=$OPTARG;; b) base=$OPTARG;;
    d) dev=$OPTARG;; D) devname=$OPTARG;; W) wimg=$OPTARG;;
    *) echo "usage: $0 -i Image.gz-dtb -o out.zip -n name [-v version] [-b base.zip] [-d codenames] [-D display-name] [-W whyred Image.gz-dtb]" >&2; exit 2;;
  esac
done
[ -f "${img:-}" ] && [ -n "${out:-}" ] && [ -n "${name:-}" ] || { echo "need -i (existing file), -o and -n" >&2; exit 2; }
ver=${ver:-$name}
if [ -n "$wimg" ]; then
  [ -f "$wimg" ] || { echo "-W: $wimg is not a file" >&2; exit 2; }
  [ -z "$dev" ] || { echo "-W and -d cannot be combined" >&2; exit 2; }
fi
# these end up inside sed replacement text and Aroma/edify strings
for v in "$name" "$ver"; do
  case "$v" in *[\"\\\&\|\$\`]*) echo "name/version must not contain \" \\ & | \$ \`" >&2; exit 2;; esac
done

# Codenames that may flash every zip, in addition to the build's own devices.
EXTRA_DEVICES=${EXTRA_DEVICES-bouquet}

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

# Split Image.gz-dtb into Image.gz + kernel.dtb. gzip stops at its own trailer;
# whatever follows is the appended DTB, which must be exactly one blob because
# the fdt patches only touch the first one.
split_image() {
python3 - "$1" "$2" <<'PY'
import sys, zlib, struct, os
src, dst = sys.argv[1], sys.argv[2]
os.makedirs(dst, exist_ok=True)
d = open(src, 'rb').read()
o = zlib.decompressobj(16 + zlib.MAX_WBITS)
o.decompress(d)
tail = o.unused_data
if len(tail) < 40 or tail[:4] != b'\xd0\x0d\xfe\xed':
    sys.exit("no appended DTB after the gzip stream (is this really an Image.gz-dtb?)")
total = struct.unpack('>I', tail[4:8])[0]
if total != len(tail):
    sys.exit("appended DTB data is %d bytes but the first FDT is %d: more than one DTB, refusing" % (len(tail), total))
open(dst + '/Image.gz', 'wb').write(d[:len(d) - len(tail)])
open(dst + '/kernel.dtb', 'wb').write(tail)
PY
}
split_image "$img" "$Z"
if [ -n "$wimg" ]; then
  split_image "$wimg" "$Z/whyred"
  dev="tulip twolip whyred"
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
# zram labels: the kernel honours an explicit size as chosen (its half-of-RAM
# limit only applies to the default), so drop San's "Recommended/Overkill" tags
sed -i \
  -e 's|^\([[:space:]]*setvar("s_zram_s1",[[:space:]]*\)".*|\1"1GB");|' \
  -e 's|^\([[:space:]]*setvar("s_zram_s2",[[:space:]]*\)".*|\1"2GB (Default, or half of RAM if that is less)");|' \
  -e 's|^\([[:space:]]*setvar("s_zram_s3",[[:space:]]*\)".*|\1"3GB");|' \
  -e 's|^\([[:space:]]*setvar("s_zram_s4",[[:space:]]*\)".*|\1"4GB");|' \
  -e 's|^\([[:space:]]*setvar("s_zram_s5",[[:space:]]*\)".*|\1"5GB (Above half of RAM may lag)");|' \
  -e 's|^\([[:space:]]*setvar("s_zram_s6",[[:space:]]*\)".*|\1"6GB (Above half of RAM may lag)");|' \
  "$cfg"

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

mkdir -p "$(dirname "$out")"
out_abs=$(cd "$(dirname "$out")" && pwd)/$(basename "$out")
rm -f "$out_abs"
(cd "$Z" && zip -qr9 "$out_abs" .)
unzip -tq "$out_abs" >/dev/null
echo "built $out_abs ($(du -h "$out_abs" | cut -f1))"
