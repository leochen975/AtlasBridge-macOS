# Security, limitations, and recovery

AtlasBridge v0.1.0 is an experimental source-only utility. It is not audited or supported by Apple. Review the source before executing it.

## Privileged scope
The only persistent privileged writes are the private country-code cache at `/private/var/db/com.apple.countryd/countryCodeCache.plist` and the dedicated `/private/var/db/atlasbridge-country/` recovery directory (root-owned 0700, backup files 0600). It uses an explicitly authorized macOS administrator dialog, stages a newly built helper in a private temporary directory, verifies its SHA-256, then cleans the staged executable. No password is handled by the program. The hash is an integrity check for the local build, not a publisher signature or independent code audit.

Read-only inspect and preview do not need privileges. Test uses only synthetic data and disposable files. The tool never sets immutable file flags, requests disabling SIP or Gatekeeper, modifies kernel or network security policy, installs a daemon, or intercepts traffic. It has no built-in HTTP client, telemetry, update mechanism or third-party runtime dependency. The optional demo opens Apple's public map view.

## Risk model
- The private cache schema, OS ownership and behavior may change. The initial live validation was one Mac; the public refactor has only been built and tested locally without privileged writes.
- The country cache is shared by location-dependent Apple services. A US value is not proof of physical location or eligibility. Maps, navigation, News, weather and other services may behave differently.
- No file lock means the OS may overwrite the values at any time. Do not try to defeat the OS's security policy or continuously rewrite the cache.
- The source-only build is not notarized and is not distributed as an app bundle. The OS's normal user and administrator safeguards remain in effect.
- Back up macOS before starting and restore before an OS update. No claim of guaranteed recovery, especially after an OS update or interaction with other region tools.

## Recovery
1. Use the same locally built project: `./atlasbridge restore`.
2. It requires a readable original backup and the same macOS build. It checks the target is an ordinary root-owned file in a root-owned directory, not locked. It attempts to verify restored bytes, retaining the backup regardless.
3. A missing/immutable cache, backup mismatch or different OS build triggers refusal. Preserve the backup; do not disable SIP. Obtain expert help rather than forcing the write.
4. Quit Maps, and if needed move its current user-level cache with `./atlasbridge refresh-cache`. Each cache move is a timestamped backup, not deletion. No saved places or Guides files are moved.

If reporting a security issue, do not post private cache contents, real coordinates, public IPs, credentials or system backup data. Report minimal reproducible behavior, OS build and sanitized error messages through GitHub issues (avoid including sensitive details in a public report).
