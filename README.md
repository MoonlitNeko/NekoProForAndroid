# Neko Max for Android

Neko Max is an Android proxy client based on [OwnBox](https://github.com/Own716/OwnBoxForAndroid),
with the core swapped to [sing-box-lx](https://github.com/Leadaxe/sing-box-lx)
(a thin sing-box fork adding XHTTP transport, AmneziaWG 3.x, MASQUE and more).

- Upstream base: OwnBox 26.12.12 (`1afa21c`)
- Core: sing-box-lx `v1.15.0-lx.1-rc.8` (sing-box 1.15 base), XHTTP enabled (`with_xhttp`)\n- Extra protocols: TrustTunnel, MASQUE (WARP), OpenVPN, OpenConnect, IKEv2 entries added on top of OwnBox
- Telegram channel: https://t.me/Nekoboxmax
- Versioning: Neko Max uses its own V1.x scheme (V1.0, V1.1, V1.2, ...), independent of OwnBox version numbers. versionCode starts at 640 and increments each release.
- Package name `com.nekomax.app`, independent from OwnBox (`com.ownbox.app`), so both can be installed side by side.

## License

GPL-3.0, same as OwnBox. All upstream copyright notices are retained.
Neko Max is not affiliated with the OwnBox or sing-box-lx authors.
