# AVB signing key (TomKing062)

`rsa4096_vbmeta.pem` is **not stored in this repo**. `scripts/fetch-avb-keys.ps1` downloads it from the public Unisoc BSP source published by TomKing062:

- Repo: https://github.com/TomKing062/vendor_sprd_proprietories-source_packimage
- Path: `sign_image/config-unisoc/rsa4096_vbmeta.pem`
- Raw URL: https://raw.githubusercontent.com/TomKing062/vendor_sprd_proprietories-source_packimage/main/sign_image/config-unisoc/rsa4096_vbmeta.pem
- SHA256: `6a224754880a57ab9cbd308267cd157d94cf05a1c8cb851aec4090e045d24121`

This is a publicly available Unisoc BSP **test key**, not a secret and not the GigaX Y11 OEM key. It is only tolerated by the bootloader because the device is unlocked. It will **not** pass verification on a locked bootloader.

The GigaX Y11 uses its own OEM key set (`vbmeta_a` SHA1 `364fe7bc…`), not this BSP key. See `docs/01-avb.md`.
