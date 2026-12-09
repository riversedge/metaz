# MetaZ 1.1.1

MetaZ edits MP4/M4V metadata on macOS: movie and TV tags, artwork, chapters,
filename changes, batch writing, presets, and AppleScript integrations. Version
**1.1.1** saves forced subtitle settings through the main write queue. MetaZ runs
natively on Apple Silicon and Intel and requires **macOS 12 Monterey or later**.

For TV metadata, edit **Show** and **Season** on the **Video** tab. With **Use
iTunes Standard for TV** enabled in Preferences, changing either fills **Artist
(Show)**, **Album**, and **Album Artist** automatically. Those fields also allow
direct edits on the **Info** tab. Episode-specific fields such as Title and
Episode ID require selecting one file when the selected files have different
values; shared fields such as Show can be edited across a whole season.

Search results put matching show names, season/episode numbers, episode titles,
and years ahead of alternatives. Whole-season results remain available. Clicking
**Src** groups by provider; matches stay ranked within each provider in either
direction. TheTVDB content ratings use episode certificates when available and
otherwise the series certificate, preferring supported US ratings such as TV-PG.
TMDB also prefers supported US TV certificates and matches ratings by country:
a US `14` maps to `TV-14`, while a Brazilian `14` does not select a US or Canadian
rating. Supported fallback certificates retain their country's rating system.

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
./build.sh --universal --dmg           # also build/Release/MetaZ-1.1.1.dmg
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

Add `--dmg` to create a compressed, read-only disk image containing MetaZ,
an **Applications** shortcut, installation instructions, and the license:

```bash
./build.sh --universal --dmg \
  --sign 'Developer ID Application: Your Name (TEAMID)'
```

Output: `build/Release/MetaZ-1.1.1.dmg` (or `build/Debug/` for a Debug build).
Open the image, drag **MetaZ.app** to **Applications**, and eject the image.
The image contains the same architectures as the app. Without `--sign`, the
image and app are signed ad hoc for local use. With `--sign`, both use the
specified identity. Packaging uses macOS's built-in tools; no extra installer
tools or Developer ID Installer certificate are needed.

To notarize, first store your Apple credentials yourself with
`xcrun notarytool store-credentials metaz-notary` (interactive). Then:

```bash
./build.sh --universal --dmg \
  --sign 'Developer ID Application: Your Name (TEAMID)' \
  --notarize metaz-notary
```

The script enables the hardened runtime, signs from the innermost code outward,
and verifies the completed app. With `--dmg --notarize`, it signs and verifies
the image, submits that outer image to Apple, then staples and validates tickets
for the image and the original app. It also writes `build/Release/MetaZ-1.1.1.zip`
containing the stapled app. Omitting `--dmg` retains the ZIP notarization workflow.
A signed build without `--notarize` has not been notarized. See
[Apple's packaging guidance](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution).
Credentials and private keys are never committed.
Notarization requires your own Apple account and certificate;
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

| Plugin | Status in 1.1.1 |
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

TheTVDB uses a **per-project key supplied by the app publisher**. Individual
users should not apply for their own API key. With an approved licensed project,
users do not need a subscription PIN. If the project instead uses the user-supported
model, users enter their own subscriber PIN in **MetaZ → TheTVDB Settings…**;
only that personal PIN is stored in macOS Keychain. Bearer tokens stay in memory.
Clearing the PIN field removes the saved PIN.
[TheTVDB explains the two access models here](https://support.thetvdb.com/kb/faq.php?id=81).

### Publisher project-key setup

Keep the project's API key out of Git. Supply it to publisher builds through a
private configuration file or CI secret. Create the ignored local configuration:

```bash
cp Config/ProviderKeys.example.plist Config/ProviderKeys.local.plist
chmod 600 Config/ProviderKeys.local.plist
# Edit TVDBProjectAPIKey in the local file, then:
./build.sh --open
# Or explicitly choose a private file for a publisher build:
./build.sh --universal --provider-keys /path/to/ProviderKeys.private.plist
```

`build.sh` inserts the project key into the built TheTVDB plugin before signing.
It does not print the value or change a tracked source plist. CI/publishers may
instead set `METAZ_TVDB_PROJECT_API_KEY` from their secret store, or point
`METAZ_PROVIDER_KEYS_FILE` at a private plist. Do not store a subscriber PIN in
these build inputs. Direct Xcode development launches can use `TVDB_API_KEY` and
optional `TVDB_PIN` as runtime overrides; ordinary users do not need them.

A distributed desktop app's project key is **extractable from the app**. Encrypting
it with a decryption key shipped in the same app does not make it confidential.
The ignored config/CI secret protects source history and build logs; it does not
hide the key from recipients of a configured build. Keep configured binaries local
until TheTVDB's project approval and key-distribution terms are understood. A
server-side proxy can keep a key off client machines if that is required later.
No key or a newly issued key is not evidence that free access has been approved.

An unconfigured build leaves TheTVDB unavailable and keeps TMDB available. The old
embedded TVDB v3 key is not used. Provider data/artwork are supplied by
[TheTVDB](https://thetvdb.com/) and [TMDB](https://www.themoviedb.org/); their key
permissions, usage terms, and availability apply. Search results retain their provider
logos, tooltips, and per-result pop-up menus; clicking a provider's source icon
opens its website when configured. Detailed credits live in **Preferences →
Plug-ins**: select a plug-in to see its information, attribution, website, and any
custom settings. There is no results footer. Plug-in bundles may supply
`MZProviderAttributionName`, `MZProviderWebsite`, `MZProviderAttributionText`, and
`MZProviderAttributionLogo` for their own credits. Otherwise their normal label
and available bundle information are shown.
**About MetaZ** also
includes TheTVDB's linked credit and TMDB's approved logo and non-endorsement notice.

## Fix forced subtitles

1. Open the **Subtitles** tab.
2. Select one video in MetaZ's file list. Its embedded subtitle tracks load
   automatically, including when you switch between videos. **Use Selected File**
   reloads the selection; **Open File…** still lets you inspect a file directly.
3. Find the subtitle by its **Track Name**, language, and track number. Select its row and choose
   **No forced samples**, **Some samples are forced**, or **All samples are forced**
   below the table. The **Forced** checkbox switches between all and none.
4. Use **Write** to save the selected file, or **Save Copy…** to export a separate file.

For a separate full-subtitle/forced-narrative pair (the Subler workflow):

1. Select the **regular** track, for example **track 5 — English [CC]**.
2. In **Forced companion**, choose **track 4 — English forced narrative**.
3. Click **Configure Pair**. This copies the regular track's language code and
   extended language tag to its companion, marks every companion sample forced,
   clears all-samples-forced on the regular track, puts editable subtitle tracks
   in one nonzero alternate group separate from audio/video, and enables only
   the selected regular subtitle track. Any audio track that already defaults to
   this regular subtitle now points to its forced companion.
4. If an audio track needs an explicit default, open **Audio defaults**, choose
   the audio track, then select the **forced companion**. This is useful when
   the spoken and subtitle language tags differ. Choose **None** to remove an
   existing audio default and let the player select by language.
5. When the status says **Pair valid**, use **Write** or **Save Copy…**.

The selector reads existing `forc` references. Choose **None** to remove a link.
It never guesses a companion from its name or language. **Language** accepts a
three-letter code such as `eng`; **Language tag** accepts an optional extended
tag such as `en-US`; **Group** and **Enabled** expose the track-header settings.
You can edit these manually instead of using **Configure Pair**.

Saving is blocked for self-links, missing or unsupported companions, multiple
references, chains/cycles, mismatched languages/tags, incorrect forced roles,
zero/mismatched subtitle groups, a subtitle group shared with audio/video/chapters,
or a group without exactly one enabled regular track. The status explains what
needs fixing. **Configure Pair** normalizes all editable subtitle groups and
their enabled flags; it does not change other subtitle languages except that of
the chosen companion. Unsupported tracks and unrelated references are preserved.

The editor changes MP4 `tx3g` display flags and pairing metadata without re-encoding or moving media
samples. **Write** and **Write All** include pending subtitle settings along with
the file’s other metadata edits. **Save Copy…** applies only the subtitle
settings to a new file and preserves the original.
Existing destination files cannot be overwritten.
When references or language tags enlarge or shrink the movie metadata, the saved
copy replaces the old movie box with free space and appends the updated movie
box. Sample offsets and media bytes remain intact; the file may grow and its
metadata may move from the beginning to the end. Files ending in an open-ended
media atom larger than 4 GiB require remuxing before metadata growth is possible.

The table lists each embedded subtitle track's format and name (when present in
track-name metadata or the media handler label). Files without a name show
**Unnamed subtitle track**. Names are displayed as supplied by the file; the app
does not infer forced status from a name such as “English (Forced).” The forced
controls read the actual flags and remain accessible at narrow tab widths.
Unsupported formats (including bitmap subtitles, closed captions, WebVTT, and
TTML) remain visible. Selecting an unsupported track shows why its forced
controls are disabled beneath the table.
Only `tx3g` timed text is editable; unsupported tracks are preserved unchanged
when saving a copy. The subtitle table excludes audio, video, and chapter tracks. If no editable
subtitles are present, **Save Copy…** is disabled.

Pending subtitle changes stay with their entry in the file list when you switch
videos or add them to the write queue. For a video opened separately using
**Open File…**, use **Save Copy…** before switching videos. Empty or multiple selections clear the table. Loading failures
appear in the tab instead of leaving the previous video's subtitles visible.

**Some samples are forced** uses individual `frcd` markers already present in
the subtitle samples. **All samples are forced** sets both required display
flags on the track. **No forced samples** clears both flags. All three choices
preserve the sample data. Fragmented
MP4s and movie metadata larger than 64 MiB are rejected explicitly. Player behavior
also depends on language selection and subtitle-track associations.

## Verification and security

```bash
Tests/run-tests.sh                  # standalone subtitle tests; TVDB fixtures after Release build
python3 Scripts/security-audit.py    # online OSV + upstream Sparkle advisory check
Tests/run-tvdb-live.sh              # opt-in live TVDB login and episode searches using private config
```

The offline tests exercise flag round trips, adding/replacing/removing companion
links, language/group validation, unsupported track preservation,
automatic selection changes, malformed files, unchanged originals,
TVDB v4 pagination/decoding, DVD numbering, and cancellation. The separate live
TVDB check uses the production provider code to authenticate without a subscriber
PIN and verify real episode metadata for Breaking Bad and Severance. It accepts
an optional private plist path and never prints the key, token, or response body;
it is not run automatically in CI. If FFmpeg and ffprobe happen
to be installed, they also verify that real MP4 media packet hashes and timestamps
are unchanged after flag and pairing edits, with movie metadata before or after
the media. These tools are optional and are not runtime dependencies.

See [SECURITY.md](SECURITY.md) for findings, mitigations, remaining limits, and
[docs/dependencies.md](docs/dependencies.md) for native helper provenance and rebuild
instructions. CI builds and verifies a universal app without signing secrets; its
app archive and DMG are ad hoc signed and are not notarized public releases.

## Contributing

Report bugs and feature requests using the [issue tracker](https://github.com/griff/metaz/issues).
Create a feature branch, preserve existing functionality, run the Release build and
verification above, and submit a pull request with the results.
