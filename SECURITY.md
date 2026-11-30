# Security review — MetaZ 1.1.0

Reviewed November 25, 2026. The original checkout had known high-severity dependency
advisories. Those dependencies have been upgraded. The final scan reports **no
critical/high findings in the 17 locked Ruby packages or current Sparkle release**.
One upstream medium Sparkle advisory remains a version match; MetaZ blocks the
installer-package update path involved. This is a scoped dependency and source
review, not a guarantee that every native parser or legacy feature is free of bugs.

## Scope and repeatable scan

Run `python3 Scripts/security-audit.py` with network access. It queries OSV for every
Ruby gem in `Gemfile.lock`, retrieves each matching advisory’s severity, and checks
Sparkle’s public upstream security advisories against the version pinned in
`Scripts/bootstrap.bash:5`. It writes `build/security-audit.json`, exits 1 on
critical/high/unknown findings, and exits 2 if the scan cannot complete. It does not
classify a failed network lookup as a clean scan.

Checked-in evidence: [original Ruby scan](docs/osv-before.json),
[updated Ruby scan](docs/osv-after.json), and [final audit](docs/security-audit.json).
Ruby tooling is not bundled into the app. Native components were additionally
reviewed using their versions, linked libraries, upstream advisories, architecture
inspection, and targeted tests; their coverage is less comprehensive than the
package scan. See [dependency provenance](docs/dependencies.md).

## High findings addressed

1. **Sparkle 1.27.1 update-signature bypass — CVE-2025-0509 /
   GHSA-wc9m-r3v6-9p5h.** A malicious payload can bypass the older update verification
   layer if the attacker satisfies the advisory’s prerequisites. Replaced the
   framework with checksum-pinned **2.10.1**, migrated to Sparkle 2’s updater
   controller, and added publisher-specific HTTPS/Ed25519 configuration. Local
   builds no longer contact the original project’s feed. See `Scripts/bootstrap.bash`,
   `App/src/MZUpdater.m`, and `build.sh`.
   [Upstream advisory](https://github.com/advisories/GHSA-wc9m-r3v6-9p5h),
   [maintainer’s 1.27.3 backport explanation](https://github.com/sparkle-project/Sparkle/discussions/2551).

2. **Addressable 2.8.0 template denial of service — CVE-2026-35611 /
   GHSA-h27x-rffw-24p4.** Updated the optional Ruby release-tool dependency to
   **2.10.0** via `Gemfile`/`Gemfile.lock`. A package-level match was confirmed;
   exploitation through these release scripts was not demonstrated. The upgrade
   also removes six additional lower-severity Addressable matches.
   [Advisory](https://osv.dev/vulnerability/GHSA-h27x-rffw-24p4).

3. **Faraday 1.5.1 uncontrolled recursion — CVE-2026-54297 /
   GHSA-98m9-hrrm-r99r.** Updated to the patched **1.10.6** compatibility release.
   This is optional Ruby tooling, not an app network listener. The upgrade also
   removes the medium SSRF advisory GHSA-33mh-2634-fwr2. Applicability of either
   issue to the scripts’ actual trusted inputs is more limited than generic
   package severity.
   [Maintainer advisory](https://github.com/lostisland/faraday/security/advisories/GHSA-98m9-hrrm-r99r).

## Medium findings and mitigations

4. **MP4v2 chapter sample out-of-bounds reads — CVE-2024-58397 / upstream #53.**
   The bundled helper reported MP4v2 2.1.3, which can read chapter title data beyond
   the actual sample. Rebuilt the universal static helper from pinned source with
   `Plugins/AtomicParsley/resources/mp4v2-chapter-bounds.patch:7`, which rejects
   null/short samples and caps title length to the available sample bytes. The
   original chapter import/list interface is preserved. This patch addresses this
   specific read; it is not a complete audit of MP4v2.
   [Upstream issue](https://github.com/enzo1982/mp4v2/issues/53).

5. **Sparkle package replay — GHSA-gcjm-h3jh-p2vc.** The public advisory matches
   all stable versions at review time. MetaZ distributes application archives and
   explicitly rejects other installation types in `App/src/MZUpdater.m:34`, closing
   the installer-package path for configured updates. The scan deliberately still
   reports the medium version match; it does not silently suppress it.
   [Maintainer advisory](https://github.com/sparkle-project/Sparkle/security/advisories/GHSA-gcjm-h3jh-p2vc).

## Other hardening and remaining limits

- Removed the retired legacy XML TVDB and duplicate Objective-C TMDB providers,
  their exported ASIHTTP wrapper, and all ASIHTTP compilation inputs. Old registered
  submodule metadata remains only for historical checkouts. Retired plugin bundle
  IDs are rejected before loading in `Framework/src/MZPluginController.m:459`.
- TheTVDB's project API key is supplied by the publisher through an ignored local
  plist or CI build environment, then inserted into the built plugin before signing.
  It is absent from tracked source and build logs, but extractable from a configured
  desktop binary; encryption with a bundled decryption key cannot conceal it.
  Only the user's optional subscriber PIN is stored in macOS Keychain. Bearer tokens
  stay in memory, login omits an empty PIN, and pagination rejects unexpected origins.
  Project licensing and redistribution permission must be confirmed separately.
  TMDB’s
  pre-existing application API key remains; it is a client identifier and cannot
  be treated as a confidential server secret in a distributed desktop binary.
- Network transport errors now propagate correctly instead of being swallowed;
  displayed HTTP errors omit query strings. Search strings escape reserved query
  characters. System profiling is disabled by default.
- Subtitle edits use bounded movie-box parsing for `tx3g` flags, `forc` references,
  language tags, alternate groups, and track-enabled flags. Pairings are validated
  before saving. Saving requires a new filename, checks the source and copied movie
  box, then reopens and validates the result before publishing it. Metadata growth
  retires the old movie box and appends the new one without moving media or changing
  chunk offsets. Unsupported track bytes and unrelated references are preserved.
  Tests cover malformed boxes, invalid pairings, and real-file packet preservation
  with metadata before or after media. This editor does not decode media.
- Hardened-runtime releases retain `disable-library-validation` to support existing
  third-party plugins and the Apple Events entitlement to retain TV/AppleScript
  integration. A user-installed native plugin executes with the app’s privileges;
  this is a trust boundary, not a sandboxed extension model.
- Legacy presets/drag-and-drop still use old keyed-unarchiving APIs. No exploit or
  confirmed high/critical finding was established in this review. Modern secure
  decoding is a separate migration with compatibility implications for saved data.
- AtomicParsley’s supplied universal binary and old GTM/KVO utilities have incomplete
  independently reproduced provenance. Absence of an OSV result does not certify
  native binaries, OS frameworks, or malformed-media handling as safe. Some older
  MP4v2 memory-leak advisories may remain; all native parser paths were not fuzzed.
- Live TheTVDB login and episode searches were verified with the local project key
  and no subscriber PIN on November 28, 2026, using the production provider sources.
  The key and bearer token were not logged. Fixture tests additionally cover
  request/response shapes and edge cases. Developer ID signing
  and Apple notarization require publisher credentials and were not exercised;
  local ad hoc signing and signature verification were exercised.

## Reporting

Report suspected vulnerabilities privately to the project maintainer where a
private reporting channel is available. Include the version, reproduction steps,
and a minimal sample; do not post private API credentials or personal media.
