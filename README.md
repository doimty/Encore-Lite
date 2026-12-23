# Encore-Lite

Run App Store apps that require iOS 17 or 18 on a jailbroken iPhone X (A11) with iOS 16.

An app's binaries are rewritten so that the APIs iOS 16 lacks come from shared compatibility libraries. Drivers, the
keybag, media and network services stay iOS 16's own. Newer SwiftUI apps can use iOS 27's SwiftUI, relinked from the shared
cache as ordinary libraries.

There is a package for Sileo at <https://repo.px86.dev>. It adapts apps on the phone, right after the App Store installs them, and
covers apps that work with iOS 16's own SwiftUI. It comes for rootful and rootless jailbreaks.
See [docs/TWEAK.md](docs/TWEAK.md).

This is a research project tested on one device, and **a fresh clone does not build**: it needs inputs that cannot be
distributed (below).

## Limits

Apps that require iOS 26 cannot run, because iOS 16 cannot open their encryption.

Known problems: menus with an app's own button style are not drawn in apps listed in `shims/modern/linked-on.txt`, Perplexity's
widget crashes, and widgets can exceed iOS 16's memory limit.

## How it works

1. `scripts/rewrite_installed.py` takes an app installed from the App Store, decrypts it on the phone, finds what iOS 16 lacks,
   points those imports at the compatibility library, signs it again and replaces the files after a backup.
   See [docs/REWRITE-IOS16.md](docs/REWRITE-IOS16.md).
2. `shims/` holds the libraries: `EncoreApps16` for apps on iOS 16's SwiftUI, `EncoreModern16` for apps on the ported one.
3. `tweak/` does step 1 on the phone itself, for apps on iOS 16's SwiftUI.
4. `scripts/modern/` relinks the iOS 27 SwiftUI family. [docs/modern](docs/modern) describes the parts it needs from UIKit,
   Foundation, the Swift runtime and the graphics stack.

[docs/RUNTIME.md](docs/RUNTIME.md) explains the individual fixes.

## Inputs you have to supply

- A jailbroken phone reachable over USB, and `local/takeover/phone`, a script that runs a command on it as root
  ([example](scripts/phone.example.sh)).
- The iOS 27 shared cache from an IPSW, in `local/ios27` or named by `ENCORE_IOS27_CACHE`.
- iOS 16 export lists (`scripts/build_ios16_tbds.py`), and baseline objects in `local/takeover/base` that are not published.
- `shims/modern/swift/SFSymbols/SymbolOrderData.swift`: the symbol order tables of iOS 27's SFSymbols, as the string constants
  `SymbolOrder.swift` reads. They are Apple's data and are not included.
- macOS with Apple's command line tools, `ldid`, `ipsw`, `libimobiledevice` and Python 3 with NumPy.

## License

[GPL-3.0](LICENSE). Some files come from other projects under their own terms: see
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

Not affiliated with Apple or any app developer. App names belong to their owners.
