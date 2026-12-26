# 🧭 AtlasBridge · 寰图

**A small, auditable macOS country-region experiment for international Apple Maps.**

[简体中文](README.zh-CN.md) · [Security and recovery](SECURITY.md) · [Attribution](NOTICE.md)

AtlasBridge isolates one task: inspect the Mac's cached country estimates, preview a targeted US-country change, optionally apply it with explicit administrator authorization, and restore the original byte-for-byte backup. It does not install a third-party app or alter system security settings.

> **Experimental v0.1.0, not an Apple-supported unlock.** The initial minimal no-lock trial worked on one M-series Mac running macOS 27.3 (26C62), with a US network exit. The user confirmed that the map became visible. The public source was then narrowed further and built, inspected, dry-run and tested against a disposable synthetic cache. The packaged refactor has not been separately applied to another live system. 3D coverage and availability depend on Apple's service and location; neither compatibility nor persistent success is guaranteed.

## What it does

- `inspect`: prints only cached combined, Wi-Fi, network and location **country codes**; no location coordinates or account data.
- `preview`: in-memory conversion to US and schema verification, no system write.
- `test`: synthetic fixture plus disposable file round-trip, no system cache access or administrator privileges.
- `apply`: explicitly authorized, source-built helper creates a private original backup, records the macOS build, changes only relevant fields in the country cache, preserves file ownership/mode, and verifies the result. It **does not lock the file**.
- `restore`: copy the original bytes back on the same macOS build; refuses if the path is missing, locked or the backup is invalid. Original backup stays retained.
- `refresh-cache`: move, rather than delete, the user-level GeoServices cache to a timestamped backup. Requires Maps to be closed first; never touches saved places or Guides.
- `demo`: open New York in the native Maps app via Apple's public Maps URL.

## Quick start

Requirements: macOS with Xcode Command Line Tools or Xcode; network route capable of loading Apple Maps. Verified build: macOS 27.3 (26C62), Apple Silicon. No other macOS release or Intel Mac has been tested.

```bash
git clone https://github.com/leochen975/AtlasBridge-macOS.git
cd AtlasBridge-macOS
./build.sh
./atlasbridge inspect
./atlasbridge test
./atlasbridge preview
```

If you accept the risks below, choose to apply explicitly:

```bash
./atlasbridge apply
```

Type YES. macOS shows its standard administrator authorization dialog; the helper does not ask for or store your password. Quit Maps normally, optionally run `./atlasbridge refresh-cache`, then run `./atlasbridge demo`. Allow the map service to fetch its new configuration and tiles. If the map doesn't render or you no longer need the change, restore:

```bash
./atlasbridge restore
```

Quit and reopen Maps afterwards. The original backup is kept under a private root-owned directory. v0.1.0 is intentionally a single apply/restore experiment; it refuses a second apply if a backup already exists rather than overwriting the original. Do not delete the backup to force a retry.

## Security boundaries

| AtlasBridge does | AtlasBridge does **not** |
|---|---|
| Modify a single private country-code cache with admin approval | Disable SIP, AMFI, Gatekeeper or secure boot |
| Save and verify a root-owned backup before writing | Install kernel extensions, root certificates, proxies or background services |
| Rebuild a locally inspectable binary; validate its hash before privileged execution | Ship prebuilt executables, fetch remote scripts, auto-update, or use telemetry |
| Keep the cache unlocked; allow macOS to replace it normally | Simulate GPS coordinates, access Apple ID, or modify hosts / DNS / network configuration |

**Not risk-free.** The country cache is a private, system-wide OS implementation detail. Changing it may affect Maps, News, weather, Spotlight, other region-dependent services or navigation. macOS may overwrite it or change the schema on update. Keep a system backup, restore before updating macOS, and use the tool only on devices you own. If the system denies a write, stop; do not lower security settings. Hash verification protects the locally staged helper, not against malicious source code. This project has not undergone an independent security audit.

The tool will not create a missing cache, replace an existing backup, modify an immutable cache, or automatically restore a backup from a different macOS build. Restoring a cache cannot guarantee that Apple servers or map data immediately return to their previous state.

## Project status

- v0.1.0: source-only experimental release.
- Initial single-device proof: after the no-lock country-only trial, Apple's newly downloaded resource manifest contained no AutoNavi or China-specific endpoints, and the user confirmed the map loaded. SIP and Gatekeeper remained enabled.
- No account, usage analytics, location coordinates, real cache files or personal backups published.
- No claim of unlocking Apple Intelligence, other Apple services, subscriptions, or creating 3D data in areas not covered by Apple.

## License & credit

GPL-3.0-only. Core country-cache code is adapted from [MacOverseas v1.4.7](https://github.com/yushu-ing/MacOverseas/tree/v1.4.7), retaining only the macOS country-cache implementation and removing unrelated engines. See [NOTICE.md](NOTICE.md). This independent project is not affiliated with Apple or the original project.
