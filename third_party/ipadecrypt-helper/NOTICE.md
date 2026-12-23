# ipadecrypt helper (vendored source)

Source files in this directory are from the MIT-licensed
[londek/ipadecrypt](https://github.com/londek/ipadecrypt) project.
They are the on-device FairPlay decryption helper. See `LICENSE` for terms.

Changed here: `--out-dir`, which leaves the decrypted app in a folder instead of packing an IPA.

Local build: `scripts/build_decrypt_helper.sh` (output `build/decrypt/ipadecrypt-helper-arm64`).
