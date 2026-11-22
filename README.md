# Veyra

A package installer for the **jailbroken Apple TV 3** (2012/2013, Apple TV
Software 8.4.x), on the Apple TV main menu. Think Cydia, Sileo or Zebra, made for
the remote and the TV.

blackb0x already installs Cydia's package tools (`apt`, `dpkg`) on the Apple TV,
but not a way to use them from the couch. Veyra is that:

- **Updates**, **Available** and **Installed** tabs for Apple TV packages
  (the thousands of iPhone-only packages in saurik's repo are left out, and so
  are the system packages)
- Install, update and remove from a package's page, with apt's output live on
  screen and a **Restart Main Menu** button when an app was added or removed
- **Sources**: add an apt repo with an on-screen keyboard, or remove one
- **Refresh** (or Play/Pause) runs `apt-get update`

| | |
|---|---|
| ![Updates](docs/screenshots/updates.jpg) | ![Package](docs/screenshots/package.jpg) |
| ![Installing](docs/screenshots/task.jpg) | ![Installed](docs/screenshots/installed.jpg) |
| ![Sources](docs/screenshots/sources.jpg) | ![Add source](docs/screenshots/keyboard.jpg) |

The screenshots are of Veyra's real UI code in the iOS Simulator, with demo
package data (`make screenshots`).

## How it works

Veyra runs inside AppleTV.app as a BackRow appliance (loaded by beigelist). That
process can't run apt: apt needs root, and a package's install script may
restart AppleTV.app halfway through. So Veyra writes a one-line request
(`install <package>`, `add-source <url>`, ...) into
`/var/mobile/Library/Veyra/queue`, and launchd starts
[`veyra-helper`](helper/veyra-helper) as root whenever a file appears there
(`QueueDirectories`). The helper runs apt and writes its output and status
beside the queue; Veyra shows them. An install keeps going even if the main
menu restarts, and Veyra picks the task up again when reopened.

The helper only accepts plain package names and `http(s)` addresses, runs apt
without a shell, only ever edits its own sources file
(`/etc/apt/sources.list.d/veyra.list`), refuses to remove the packages the main
menu needs (beigelist, Substrate, apt itself), and refuses a removal that would
also remove other packages.

Package data is read straight from apt's own files (the downloaded `Packages`
lists and dpkg's status database), so browsing needs no root and no network.

## Repos need plain HTTP

The Apple TV's OpenSSL is 0.9.8, which can't connect to today's HTTPS servers
(GitHub Pages included). Serve your repo over plain HTTP on your network, for
example a folder of `.deb` files plus a `Packages` index on a Raspberry Pi.
`tools/package.py` builds both without dpkg:

```sh
python3 tools/package.py index /path/to/repo     # Packages, Packages.gz, Packages.bz2
```

## Installing

Veyra and its sister packages ([Jellyfin](https://github.com/mattkje/jellyfin-appletv3),
Canvas) are in a public repo: **`http://repo.mattikjellstadli.com/`**
(plain `http://` on purpose: the Apple TV can't use modern HTTPS).

The first install is over SSH (root password `alpine` unless you changed it):

```sh
echo 'deb http://repo.mattikjellstadli.com/ ./' > /etc/apt/sources.list.d/veyra.list
apt-get update && apt-get install io.github.mattkje.veyra
```

After that Veyra updates itself, and the rest installs from Veyra's Available tab.

## Building

You need a Mac with Xcode, plus [libimobiledevice](https://libimobiledevice.org)
and `ldid` (`brew install libimobiledevice ldid`).

```sh
make sdk                                       # once: iPhoneOS 9.3 SDK stubs from theos/sdks
make deb                                       # build/repo/io.github.mattkje.veyra_<version>_iphoneos-arm.deb
make publish REPO_DEST=myserver:/srv/atv-repo  # copy it there and re-index the repo
```

The version is `CFBundleVersion` in `Info.plist`. `make screenshots` runs the UI
in the iOS Simulator against `tools/shots/demo`, with the real helper script and
a fake `apt-get`.

## Credits

- The BackRow appliance glue is shared with
  [Jellyfin for Apple TV 3](https://github.com/mattkje/jellyfin-appletv3); the
  technique was learnt from Kodi's ATV2 port (`xbmc/osx/atv2`, Kodi 14)
- Version ordering follows dpkg's (`deb-version(7)`)

## License

GPL-3.0. See [LICENSE](LICENSE).
