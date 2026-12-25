#!/bin/bash
# Generates the launcher icons and native splash images from the mascot.
# Needs ffmpeg. Run from melobi-app/:  tool/make_branding.sh
#
# Colour: the mascot's coral (#FF8772), as in the logo; the white note sits on it.
# It is the warm token with the most contrast against the yellow mascot, and
# the same colour is used behind the app's in-app loading splash.
set -euo pipefail
cd "$(dirname "$0")/.."
FF=${FFMPEG:-/opt/homebrew/bin/ffmpeg}
BG=0xFF8772
SRC=assets/branding/mascot_source.png
B=assets/branding
RES=android/app/src/main/res
mkdir -p "$B"

# mascot SIZE FRACTION OUT : transparent square, mascot scaled to FRACTION of SIZE.
mascot() {
  local size=$1 frac=$2 out=$3 inner
  inner=$(awk "BEGIN{printf \"%d\", $size*$frac}")
  "$FF" -v error -y -i "$SRC" -vf "scale=$inner:$inner:flags=lanczos,pad=$size:$size:(ow-iw)/2:(oh-ih)/2:color=0x00000000" "$out"
}
# onbg SIZE FRACTION RADIUS_FRACTION BOXFRACTION OUT : mascot on the red, optionally a rounded box.
onbg() {
  local size=$1 frac=$2 rad=$3 box=$4 out=$5 inner h r
  inner=$(awk "BEGIN{printf \"%d\", $size*$frac}")
  h=$(awk "BEGIN{print $size*$box/2}")
  r=$(awk "BEGIN{print $size*$rad}")
  local alpha="1"
  if [ "$rad" != "0" ]; then
    alpha="clip(($r+0.5)-hypot(max(abs(X-$size/2)-($h-$r),0),max(abs(Y-$size/2)-($h-$r),0)),0,1)*255"
    alpha="$alpha"
  fi
  if [ "$rad" = "0" ]; then
    "$FF" -v error -y -f lavfi -i "color=c=$BG:s=${size}x${size}" -i "$SRC" \
      -filter_complex "[1]scale=$inner:$inner:flags=lanczos[m];[0][m]overlay=(W-w)/2:(H-h)/2,format=rgb24" -frames:v 1 "$out"
  else
    "$FF" -v error -y -f lavfi -i "color=c=$BG:s=${size}x${size}" -i "$SRC" \
      -filter_complex "[1]scale=$inner:$inner:flags=lanczos[m];[0][m]overlay=(W-w)/2:(H-h)/2,format=rgba,geq=r='r(X,Y)':g='g(X,Y)':b='b(X,Y)':a='$alpha'" -frames:v 1 "$out"
  fi
}

# Master images kept in the repo.
mascot 1024 0.60 $B/icon_foreground.png            # Android adaptive foreground (safe zone)
onbg 1024 0.80 0 1 $B/icon_ios.png                 # iOS: opaque, no rounding (iOS masks it)
onbg 1024 0.66 0.18 0.805 $B/icon_macos.png        # macOS: rounded box with margin
mascot 1024 0.5556 $B/splash_icon.png              # native splash

# Android adaptive icon: foreground 108dp per density, background is a colour.
for d in mdpi:108 hdpi:162 xhdpi:216 xxhdpi:324 xxxhdpi:432; do
  mascot "${d#*:}" 0.60 "$RES/mipmap-${d%%:*}/ic_launcher_foreground.png"
done
# Legacy (pre-8) icon, 48dp, rounded square.
for d in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  onbg "${d#*:}" 0.80 0.2 1 "$RES/mipmap-${d%%:*}/ic_launcher.png"
done
mkdir -p $RES/mipmap-anydpi-v26
cat > $RES/mipmap-anydpi-v26/ic_launcher.xml <<'X'
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
X
cat > $RES/values/colors.xml <<'X'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#FF8772</color>
</resources>
X
# Native splash image: 288dp canvas (Android 12 splash icon size).
for d in mdpi:288 hdpi:432 xhdpi:576 xxhdpi:864 xxxhdpi:1152; do
  mkdir -p "$RES/drawable-${d%%:*}"
  mascot "${d#*:}" 0.5556 "$RES/drawable-${d%%:*}/splash_icon.png"
done

# iOS app icon (single 1024 universal image) and launch image (164pt square).
IOS=ios/Runner/Assets.xcassets
for f in $IOS/AppIcon.appiconset/*.png; do
  s=$("$FF" -hide_banner -i "$f" 2>&1 | grep -o ' [0-9]*x[0-9]*[ ,]' | head -1 | tr -d ' ,' | cut -dx -f1 || true)
  onbg "$s" 0.80 0 1 "$f.tmp.png"; mv "$f.tmp.png" "$f"
done
mascot 164 1 $IOS/LaunchImage.imageset/LaunchImage.png
mascot 328 1 $IOS/LaunchImage.imageset/LaunchImage@2x.png
mascot 492 1 $IOS/LaunchImage.imageset/LaunchImage@3x.png

# macOS app icon.
MAC=macos/Runner/Assets.xcassets/AppIcon.appiconset
for s in 16 32 64 128 256 512 1024; do
  "$FF" -v error -y -i $B/icon_macos.png -vf "scale=$s:$s:flags=lanczos" "$MAC/app_icon_$s.png"
done
echo "Branding generated."

# Web: browser tab, home-screen icons (maskable ones keep a safe zone).
if [ -d web ]; then
  onbg 64 0.86 0.2 1 web/favicon.png
  for d in 192 512; do
    onbg $d 0.80 0.2 1 web/icons/Icon-$d.png
    onbg $d 0.62 0 1 web/icons/Icon-maskable-$d.png
  done
fi
