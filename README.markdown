# MetaZ 1.1.0

MetaZ edits MP4/M4V metadata on macOS: movie and TV tags, artwork, chapters,
filename changes, batch writing, presets, and AppleScript integrations. Version
**1.1.0** starts the modernized 1.1 release series, with native Apple Silicon and
Intel support. Requires **macOS 12 Monterey or later**.

## Build and run locally

Install full [Xcode](https://developer.apple.com/xcode/) and open it once to install
its components and accept its license. Select it as the active developer directory
if needed (`sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer`).
Command Line Tools alone are insufficient for compiling the application’s nibs.

```bash
git clone https://github.com/griff/metaz.git
cd metaz
./build.sh --open
```

`build.sh` downloads the pinned source dependency and checksum-verifies the pinned
Sparkle framework, builds for your Mac’s architecture, signs the app and all nested
components **ad hoc**, and verifies the signatures. No Apple developer account,
Carthage, Homebrew, Ruby, or Rosetta is required for a normal build. The first build
needs access to GitHub. Output: `build/Release/MetaZ.app`.

```bash
./build.sh --universal                 # arm64 + x86_64, including all native plugins
./build.sh --arch arm64 --open         # Apple Silicon
./build.sh --arch x86_64               # Intel
./build.sh --configuration Debug       # build/Debug/MetaZ.app
./build.sh --skip-bootstrap            # reuse already downloaded dependencies
./build.sh --help
```

To work in Xcode, run `./init.sh`, open `MetaZ.xcodeproj`, select the **MetaZ**
scheme, and build. Use `build.sh` for the documented nested signing and release
verification. The old Package/Travis/DSA release flow is superseded by this script.

## Signing and distribution

Ad hoc signing is for local use. To share a Gatekeeper-recognized build, use a
Developer ID Application certificate installed in your login Keychain:

```bash
./build.sh --universal --sign 'Developer ID Application: Your Name (TEAMID)'
```

To notarize, first store your Apple credentials yourself with
`xcrun notarytool store-credentials metaz-notary` (interactive). Then:

```bash
./build.sh --universal \
  --sign 'Developer ID Application: Your Name (TEAMID)' \
  --notarize metaz-notary
```

The script enables the hardened runtime, signs from the innermost code outward,
verifies the completed app, waits for Apple’s notarization, staples and validates
the ticket, and writes `build/Release/MetaZ-1.1.0.zip`. Credentials and private keys
are never committed. Notarization requires your own Apple account and certificate;
it is separate from the local build. Optional third-party plugins and AppleScript
support are retained; see [the security review](SECURITY.md) for the associated
entitlements.

### Optional automatic updates for publishers

Local builds leave automatic updates unconfigured, so a fork does not silently
use the original project’s update feed. **Check for Updates** explains this when
no publisher feed is configured. To publish updates, generate an Ed25519 key using
`build/dependencies/sparkle-tools/generate_keys`, keep the private key in Keychain,
and set both values before building:

```bash
export METAZ_UPDATE_FEED_URL='https://your-domain.example/metaz/appcast.xml'
export METAZ_UPDATE_PUBLIC_KEY='YOUR_BASE64_ED25519_PUBLIC_KEY'
./build.sh --universal --sign 'Developer ID Application: Your Name (TEAMID)'
```

Distribute signed application archives (`.zip`), sign each final archive using
`build/dependencies/sparkle-tools/sign_update`, and include its `sparkle:edSignature`,
`length`, version, and minimum macOS 12 in your HTTPS appcast. Sign the archive after
notarization/stapling, when its bytes are final. MetaZ rejects installer-package
updates. Do not use the historical DSA/SHA-1 signing scripts for new releases.
See [Sparkle’s publishing instructions](https://sparkle-project.org/documentation/publishing/).

## Metadata providers and plugins

| Plugin | Status in 1.1.0 |
| --- | --- |
| TheTVDB 4 | TV search, episode metadata, aired/DVD numbering, artwork, and browser links through the v4 API. |
| TheMovieDbNG | Movie and TV searches through TMDB’s supported v3 API; retained as the modern provider. |
| AtomicParsley | Metadata and artwork reading/writing; universal bundled helper. |
| Chapter helper | Universal static MP4v2 helper, retaining MetaZ’s chapter format and import interface; rebuilt with chapter bounds checks. |
| AlertWindow / OSXNotification | Completion notifications retained. |
| AppleScript / TV / iTunes | Script integrations retained, with existing OS-version restrictions. |
| TheTVDB legacy XML / v3 API | Retired APIs removed or replaced by v4. The `TheTVDB3` target/bundle identifier remains stable for plugin preferences and metadata compatibility; its displayed name is **TheTVDB 4**. |
| TheMovieDb legacy Objective-C provider | Removed in favor of TheMovieDbNG, avoiding duplicate results and obsolete ASIHTTP transport. |
| Amazon / TagChimp | Removed stale schemes; their source/targets were already absent from this checkout. |

Open **MetaZ → TheTVDB Settings…** and enter a **v4 API key** and, if required by
that key, a subscriber PIN. Obtain these from [TheTVDB](https://thetvdb.com/dashboard/account/apikey).
The old embedded v3 key cannot authenticate against v4. Credentials are saved in
macOS Keychain; bearer tokens stay in memory and are renewed after authentication
expiry. Clearing the fields removes the saved credentials. Developers may instead
set `TVDB_API_KEY` and optional `TVDB_PIN` in the launch environment (these override
Keychain). Searches without credentials report a configuration error.

Provider data/artwork are supplied by [TheTVDB](https://thetvdb.com/) and
[TMDB](https://www.themoviedb.org/). Their availability, key permissions, and usage
terms apply. No personal TheTVDB credentials are included in the repository.

## Fix forced subtitles

1. Open the new **Subtitles** tab.
2. Choose **Use Selected File** for one item in MetaZ’s file list, or **Open File…**
   to inspect a file directly.
3. Check or clear **Force Entire Track** for each timed-text subtitle track.
4. Choose **Save Copy…** and a new filename.

The editor changes the MP4 `tx3g` display flags without re-encoding or moving media
samples. The original is preserved, including unsaved metadata edits in the main
editor; save those edits first if they should be included in the subtitle copy.
The copy is a separate file and is not automatically added to the write queue.
Existing destination files cannot be overwritten.

The checkbox controls **all samples forced**. The separate **Some Forced Flag**
column shows the sample-description flag; clearing the checkbox preserves existing
per-sample `frcd` markers. It does not remove individual forced captions, extract
foreign-language dialogue, perform OCR, or convert bitmap subtitles. Fragmented
MP4s and movie metadata larger than 64 MiB are rejected explicitly. Player behavior
also depends on language selection and subtitle-track associations.

## Verification and security

```bash
Tests/run-tests.sh                  # standalone subtitle tests; TVDB fixtures after Release build
python3 Scripts/security-audit.py    # online OSV + upstream Sparkle advisory check
```

The tests exercise flag round trips, malformed files, unchanged originals, TVDB v4
pagination/decoding, DVD numbering, and cancellation. If FFmpeg and ffprobe happen
to be installed, they also verify that real MP4 media packet hashes and timestamps
are unchanged. These tools are optional and are not runtime dependencies.

See [SECURITY.md](SECURITY.md) for findings, mitigations, remaining limits, and
[docs/dependencies.md](docs/dependencies.md) for native helper provenance and rebuild
instructions. CI builds and verifies a universal app without signing secrets; its
artifact is ad hoc signed and is not a notarized public release.

## Contributing

Report bugs and feature requests using the [issue tracker](https://github.com/griff/metaz/issues).
Create a feature branch, preserve existing functionality, run the Release build and
verification above, and submit a pull request with the results.
