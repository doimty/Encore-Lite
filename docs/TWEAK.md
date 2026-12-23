# The Sileo package

`dev.px86.encore-lite` does on the phone what `scripts/rewrite_installed.py` does from a Mac, for apps on iOS 16's SwiftUI.
It is published at <https://repo.px86.dev>. The iOS 27 SwiftUI family is Apple's code, so it is not part of the package: apps
that need it are adapted for iOS 16's SwiftUI, and may not work.

It needs iOS 16, a rootful jailbreak on an A11 or older (`iphoneos-arm`), ElleKit, and AppSync Unified. The repository also carries
AppSync Unified, so that Sileo can install it as a dependency: the author's official release, unmodified, with its source.

## What happens

1. `EncoreInstaller` ([source](../tweak/installer/EncoreInstaller.m)) lets the App Store deliver, and the installer accept, apps
   whose minimum is iOS 17 or 18. It reports iOS 18.7 to the store, which then also offers newer versions of apps that
   run on iOS 16 without help. `/private/var/tmp/encore-installer.off` turns it off.
2. launchd starts `encore-patch auto` when the folder of installed apps changes. It takes apps that are as the App Store
   delivered them and require iOS 17 to 18, and for each: decrypts a copy, asks this system which imports it lacks, rewrites the
   binaries and shader libraries, signs them, keeps the originals and replaces the files. A failure is tried three times.
3. `EncoreApps16` and the smaller libraries provide what the apps ask for. `widget-memory` raises the widgets' memory limit.

The app does not open until step 2 has finished, about 20 to 60 seconds after the download.

```
encore-patch list                  what is installed, and its state
encore-patch patch <bundle id>     adapt one app now
encore-patch restore <bundle id>   put the App Store files back and leave the app alone
```

The log is `/var/log/encore-patch.log`; originals are in `/var/lib/encore-lite`. Removing the package restores every app it
adapted. An app that was adapted from a Mac against `EncoreApps16` stops working then, because the library belongs to the package.

## Building it

```
python3 tweak/build.py             build/tweak/dev.px86.encore-lite_<version>_iphoneos-arm.deb
python3 tweak/repo.py              build/tweak/repo, to copy to the web server
```

This packs components that the other build scripts left in `build/`; the version is in `tweak/package/control`.

## Same result as the Mac

The rewriter is a C++ port of `scripts/rewrite_app.py` and `scripts/modern/retarget_metallib.py`. A change to one has to be made in
the other, and these have to pass:

- `tweak/tests/parity_metallib.py`: every shader library, byte for byte.
- `tweak/tests/parity_macho.py`: every binary of twelve apps, byte for byte before signing.
- `tweak/tests/parity_device.py`: the same apps on the phone, with its own probe and system libraries. Some imports are bound
  differently there, because the Mac's symbol stubs are incomplete; the test checks that each resolves to the same thing.

An Apple Watch app inside an app is left alone by both.
