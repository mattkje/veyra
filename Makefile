# Veyra, a package installer for the Apple TV 3 (8.4, jailbroken with blackb0x).
# armv7, iOS 8 SDK stubs from theos/sdks (iPhoneOS9.3, simulator archs
# stripped so Xcode's linker accepts them): `make sdk` fetches it once.
SDK     := $(CURDIR)/sdk/iPhoneOS9.3.sdk
SDKURL  := https://github.com/theos/sdks/releases/download/master-146e41f/iPhoneOS9.3.sdk.tar.xz
TARGET  := -target armv7-apple-ios8.0 -isysroot $(SDK)
# No objc_alloc/objc_opt_* shortcuts: those runtime calls appeared in iOS 12.
# -marm: today's linker no longer sets the Thumb bit on armv7 function
# pointers, so Thumb code dies with "Illegal instruction" on the device.
CFLAGS  := $(TARGET) -marm -O2 -Wall -fno-objc-arc -fno-objc-convert-messages-to-runtime-calls -Isrc
LDFLAGS := $(TARGET) -bundle -framework UIKit -framework Foundation -framework QuartzCore \
           -framework CoreGraphics -framework ImageIO -framework CFNetwork -lobjc
BUNDLE  := build/Veyra.frappliance
# src/*.m: the BackRow glue, manual retain/release.  src/app/*.m: the app, ARC.
SRCS    := $(wildcard src/*.m)
APPSRCS := $(wildcard src/app/*.m)
OBJS    := $(SRCS:src/%.m=build/obj/%.o) $(APPSRCS:src/app/%.m=build/obj/app/%.o)
AFC2    := tools/afc2

all: $(BUNDLE)

sdk:
	mkdir -p sdk && curl -L $(SDKURL) | tar -xJ -C sdk
	find $(SDK) -type f -name '*.tbd' -exec sed -i '' -E 's/, *i386//g; s/, *x86_64//g; s/\[ *i386, */[ /g; s/\[ *x86_64, */[ /g' {} +

build/obj/app/%.o: src/app/%.m $(wildcard src/*.h) $(wildcard src/app/*.h)
	@mkdir -p $(dir $@)
	xcrun clang $(CFLAGS) -fobjc-arc -Isrc/app -c $< -o $@

# After the app rule: make 3.81 takes the first matching pattern.
build/obj/%.o: src/%.m $(wildcard src/*.h) $(wildcard src/app/*.h)
	@mkdir -p $(dir $@)
	xcrun clang $(CFLAGS) -Isrc/app -c $< -o $@

$(BUNDLE): $(OBJS) Info.plist $(wildcard resources/*.png) $(wildcard resources/English.lproj/*)
	@mkdir -p $@
	xcrun clang $(LDFLAGS) $(OBJS) -o $@/Veyra 2> build/link.log; st=$$?; grep -v liblaunch build/link.log; exit $$st
	cp Info.plist resources/*.png $@/
	cp -R resources/English.lproj $@/
	# The kernel kills unsigned code; any ad-hoc signature is accepted.
	ldid -S $@/Veyra

# Icons: resources/brand/icon.png (16:9) scaled to the sizes the main menu
# uses (188x108 in the bundle and its 720p cache, 284x161 for 1080p), with
# rounded corners (tools/round_icon.swift).
ICON      := resources/brand/icon.png
MENUICONS := build/menucache/com.apple.frontrow.appliance.veyra@720.png
$(MENUICONS): $(ICON) tools/round_icon.swift
	@mkdir -p build/menucache
	swift tools/round_icon.swift $(ICON) 188 108 $@
	swift tools/round_icon.swift $(ICON) 284 161 build/menucache/com.apple.frontrow.appliance.veyra@1080.png

icons: $(ICON) tools/round_icon.swift
	swift tools/round_icon.swift $(ICON) 188 108 resources/AppIcon.png resources/TopRowIcon.png

# ---- package and repo --------------------------------------------------------------------
# Installing the .deb links the bundle into AppleTV.app/Appliances, fills the
# menu icon cache and loads the helper's launchd job (debian/postinst).
VERSION := $(shell plutil -extract CFBundleVersion raw Info.plist)
DEB     := build/repo/io.github.mattkje.veyra_$(VERSION)_iphoneos-arm.deb
APPDIR  := /Applications/Veyra.frappliance
ROOT    := build/debroot

deb: $(DEB)
$(DEB): $(BUNDLE) $(MENUICONS) helper/veyra-helper $(wildcard debian/*) tools/package.py
	rm -rf $(ROOT)
	mkdir -p $(ROOT)/Applications $(ROOT)/usr/libexec $(ROOT)/Library/LaunchDaemons build/repo
	cp -R $(BUNDLE) $(ROOT)/Applications/
	mkdir -p $(ROOT)$(APPDIR)/menu && cp build/menucache/*.png $(ROOT)$(APPDIR)/menu/
	cp helper/veyra-helper $(ROOT)/usr/libexec/
	cp debian/io.github.mattkje.veyra.helper.plist $(ROOT)/Library/LaunchDaemons/
	python3 tools/package.py deb $(ROOT) debian $(VERSION) $@

repo: $(DEB)
	python3 tools/package.py index build/repo

# Copy the .deb to a repo on a web server and re-index everything there (other
# packages in the same repo stay): make publish REPO_DEST=host:/srv/atv-repo
publish: $(DEB)
	@test -n "$(REPO_DEST)" || { echo "usage: make publish REPO_DEST=host:/path"; exit 1; }
	rsync -t $(DEB) $(REPO_DEST)/
	# The repo's own index script (atv-repo: Release, icons and package pages).
	ssh $(firstword $(subst :, ,$(REPO_DEST))) atv-repo-index $(lastword $(subst :, ,$(REPO_DEST)))

# ---- development over USB (afc2, installed by blackb0x) -------------------------------------
# Never reboot the Apple TV over USB: with the cable attached it stops in
# Recovery Mode.  `make reload` asks the running app to quit; it is relaunched.
$(AFC2): tools/afc2.c
	clang -O2 -o $@ $< $$(pkg-config --cflags --libs libimobiledevice-1.0)

DEVCMD := /var/mobile/Media/vy_cmd.txt
reload open:
	echo $@ > build/cmd.txt && $(AFC2) put build/cmd.txt $(DEVCMD)
key:
	echo "key $(K)" > build/cmd.txt && $(AFC2) put build/cmd.txt $(DEVCMD)
shot:
	rm -f build/shot.png; $(AFC2) rm /var/mobile/Media/vy_shot.png >/dev/null 2>&1 || true
	echo shot > build/cmd.txt && $(AFC2) put build/cmd.txt $(DEVCMD)
	until $(AFC2) ls /var/mobile/Media | grep -q vy_shot.png; do sleep 1; done; sleep 2
	$(AFC2) get /var/mobile/Media/vy_shot.png build/shot.png >/dev/null
	sips -f vertical build/shot.png >/dev/null   # renderInContext misses BackRow's flip
	@ls -l build/shot.png
log:
	@$(AFC2) get /var/mobile/Media/vy_log.txt build/vy_log.txt >/dev/null && tail -30 build/vy_log.txt

clean:
	rm -rf build

.PHONY: all sdk icons deb repo publish reload open key shot log clean

# ---- screenshots ------------------------------------------------------------------------
# The app's UI code in the iOS Simulator (tools/shots), against demo apt data
# (tools/shots/demo) and the real helper script with a fake apt-get.
SIMSDK   = $(shell xcrun --sdk iphonesimulator --show-sdk-path)
SIMAPP  := build/shots/Shots.app
SIMDEV  ?= iPad Pro 11-inch (M5)

$(SIMAPP): tools/shots/main.m $(APPSRCS) $(wildcard src/app/*.h) src/VYRootView.h
	@mkdir -p $@
	xcrun clang -target arm64-apple-ios15.0-simulator -isysroot $(SIMSDK) -fobjc-arc -O1 -w \
	  -Isrc -Isrc/app tools/shots/main.m $(APPSRCS) -o $@/Shots \
	  -framework UIKit -framework Foundation -framework CoreGraphics -framework QuartzCore -framework ImageIO
	plutil -create xml1 $@/Info.plist
	plutil -insert CFBundleIdentifier -string io.github.mattkje.veyra.shots $@/Info.plist
	plutil -insert CFBundleExecutable -string Shots $@/Info.plist
	plutil -insert CFBundleName -string Shots $@/Info.plist
	plutil -insert CFBundleVersion -string 1 $@/Info.plist
	plutil -insert CFBundleShortVersionString -string 1.0 $@/Info.plist
	plutil -insert UIApplicationSceneManifest -json '{"UIApplicationSupportsMultipleScenes":false,"UISceneConfigurations":{"UIWindowSceneSessionRoleApplication":[{"UISceneConfigurationName":"Default","UISceneDelegateClassName":"ShotsScene"}]}}' $@/Info.plist
	codesign -f -s - $@

shots-run: $(SIMAPP)
	xcrun simctl boot "$(SIMDEV)" 2>/dev/null || true
	xcrun simctl install "$(SIMDEV)" $(SIMAPP)
	tools/shots/run.sh "$(STEPS)" $(LAST)

# README screenshots (docs/screenshots/*.jpg).
screenshots: $(SIMAPP)
	xcrun simctl boot "$(SIMDEV)" 2>/dev/null || true
	xcrun simctl install "$(SIMDEV)" $(SIMAPP)
	tools/shots/run.sh "open; wait 1; shot updates; key right right; wait 1; shot installed; key right; wait 1; shot sources; quit" sources
	tools/shots/run.sh "open; wait 1; key select; wait 1; shot package; key select; wait 5; shot task; quit" task
	tools/shots/run.sh "open; wait 1; key right right right; key select; wait 1; shot keyboard; quit" keyboard

.PHONY: screenshots shots-run
