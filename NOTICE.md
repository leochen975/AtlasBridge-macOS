# Attribution

AtlasBridge is derived from the GPL-3.0-licensed [MacOverseas](https://github.com/yushu-ing/MacOverseas) project, v1.4.7 (commit 5692c37), in particular `Helper/LocationCore.swift` (country-code cache inspection/patching, atomic file store, secure disk backup). Original copyright and credit belong to the upstream contributors. The full license is included in LICENSE.

Changes made on 2026-12-26: extracted the country-cache component, removed unrelated location preference engines and all code that sets or clears immutable flags, used a separate backup location, added a conservative apply/restore CLI, same-build recovery check, temporary hash-pinned privilege staging, synthetic self-test and explicit documentation. No upstream binaries or other engines are distributed.

This project is GPL-3.0-only and independent of Apple and MacOverseas. Product names refer to the systems with which this experiment interacts; no affiliation or endorsement is implied.
