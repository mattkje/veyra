#!/usr/bin/env bash
# Builds Veyra on Linux, with the same toolchain as the Makefile's Mac build:
#   ~/.local/share/ios-toolchain/linux/iphone/bin     (L1ghtmann iOSToolchain: clang, ld64, ldid)
#   ~/.local/share/ios-toolchain/sdks/iPhoneOS9.3.sdk (theos/sdks, .tbd stripped of i386/x86_64)
# The main menu icons come pre-rendered from resources/menu (`make icons` on a Mac
# renders them from resources/brand/icon.png).
#
#   ./build.sh          build/repo/io.github.mattkje.veyra_<version>_iphoneos-arm.deb
#   ./build.sh deploy   also install it on the Apple TV (ssh mkd-server -> ssh appletv)
set -euo pipefail
cd "$(dirname "$0")"
TC="${TC:-$HOME/.local/share/ios-toolchain}"
BIN="$TC/linux/iphone/bin"
SDK="${SDK:-$TC/sdks/iPhoneOS9.3.sdk}"
VERSION=$(python3 -c 'import plistlib;print(plistlib.load(open("Info.plist","rb"))["CFBundleVersion"])')
DEB=build/repo/io.github.mattkje.veyra_${VERSION}_iphoneos-arm.deb
BUNDLE=build/Veyra.frappliance
CFLAGS=(-target armv7-apple-ios8.0 -isysroot "$SDK" -marm -O2 -Wall -D_FORTIFY_SOURCE=0
        -fno-objc-arc -fno-objc-convert-messages-to-runtime-calls -Isrc -Isrc/app)

mkdir -p build/obj/app
objs=()
for f in src/*.m; do o=build/obj/$(basename "${f%.m}").o; "$BIN/clang" "${CFLAGS[@]}" -c "$f" -o "$o"; objs+=("$o"); done
for f in src/app/*.m; do o=build/obj/app/$(basename "${f%.m}").o; "$BIN/clang" "${CFLAGS[@]}" -fobjc-arc -c "$f" -o "$o"; objs+=("$o"); done

rm -rf "$BUNDLE" && mkdir -p "$BUNDLE"
"$BIN/clang" -target armv7-apple-ios8.0 -isysroot "$SDK" -bundle \
  -framework UIKit -framework Foundation -framework QuartzCore -framework CoreGraphics -framework ImageIO -framework CFNetwork -lobjc \
  "${objs[@]}" -o "$BUNDLE/Veyra" 2> build/link.log || { cat build/link.log; exit 1; }
grep -v liblaunch build/link.log || true
cp Info.plist resources/*.png "$BUNDLE/"
cp -R resources/English.lproj "$BUNDLE/"
"$BIN/ldid" -S "$BUNDLE/Veyra"

ROOT=build/debroot
rm -rf "$ROOT"
mkdir -p "$ROOT/Applications" "$ROOT/usr/libexec" "$ROOT/Library/LaunchDaemons" build/repo
cp -R "$BUNDLE" "$ROOT/Applications/"
mkdir -p "$ROOT/Applications/Veyra.frappliance/menu" && cp resources/menu/*.png "$ROOT/Applications/Veyra.frappliance/menu/"
cp helper/veyra-helper "$ROOT/usr/libexec/"
cp debian/io.github.mattkje.veyra.helper.plist "$ROOT/Library/LaunchDaemons/"
python3 tools/package.py deb "$ROOT" debian "$VERSION" "$DEB"
echo "$DEB"

if [ "${1:-}" = deploy ]; then
  # VEYRA=1 keeps postinst from killing the main menu; `reload` below restarts it.
  ssh -o BatchMode=yes -o LogLevel=ERROR mkd-server \
    "ssh -o BatchMode=yes appletv 'cat > /tmp/veyra.deb && dpkg -i /tmp/veyra.deb; rm -f /tmp/veyra.deb'" < "$DEB"
fi
