#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
usage() {
    cat <<'HELP'
Usage: ./build.sh [--universal | --arch arm64 | --arch x86_64]
                  [--configuration Debug|Release] [--sign IDENTITY]
                  [--provider-keys PRIVATE_PLIST]
                  [--dmg] [--notarize KEYCHAIN_PROFILE] [--skip-bootstrap] [--open]
Defaults: Release, host architecture, ad-hoc signing (no Apple account needed).
Output: build/Release/MetaZ.app (or build/Debug/MetaZ.app).
--sign accepts a codesign identity, e.g. "Developer ID Application: Name (TEAM)".
--notarize submits to Apple using credentials previously saved with notarytool.
--dmg also creates build/<configuration>/MetaZ-<version>.dmg for drag-to-install.
      Uses --sign for the image too; --notarize notarizes and staples the image.
--provider-keys reads project keys from a private plist; key values are never logged.
HELP
}
arch=$(uname -m)
configuration=Release
identity=-
profile=
bootstrap=1
launch=0
make_dmg=0
provider_keys_file=${METAZ_PROVIDER_KEYS_FILE:-"$PWD/Config/ProviderKeys.local.plist"}
while [[ $# -gt 0 ]]; do
    case "$1" in
        --universal) arch='arm64 x86_64'; shift ;;
        --arch|--configuration|--sign|--notarize|--provider-keys)
            [[ $# -ge 2 && -n "$2" ]] || { usage; exit 2; }
            case "$1" in
                --arch) arch="$2" ;;
                --configuration) configuration="$2" ;;
                --sign) identity="$2" ;;
                --notarize) profile="$2" ;;
                --provider-keys)
                    [[ -f "$2" && -r "$2" ]] || { echo 'Cannot read the private provider configuration.' >&2; exit 2; }
                    provider_keys_file="$2" ;;
            esac
            shift 2 ;;
        --skip-bootstrap) bootstrap=0; shift ;;
        --dmg) make_dmg=1; shift ;;
        --open) launch=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) usage; exit 2 ;;
    esac
done
case "$arch" in arm64|x86_64|'arm64 x86_64') ;; *) echo 'Unsupported architecture' >&2; exit 2 ;; esac
case "$configuration" in Debug|Release) ;; *) echo 'Use Debug or Release' >&2; exit 2 ;; esac
if [[ -n "$profile" && "$identity" == - ]]; then
    echo '--notarize requires --sign with a Developer ID Application identity.' >&2; exit 2
fi
xcodebuild -version
if [[ $bootstrap == 1 ]]; then bash Scripts/bootstrap.bash; fi
for tool in AtomicParsley mp4chaps; do
    for requested in $arch; do
        lipo "Plugins/AtomicParsley/resources/$tool" -verify_arch "$requested"
    done
done
xcodebuild -project MetaZ.xcodeproj -scheme MetaZ -configuration "$configuration" \
    -derivedDataPath "$PWD/build/DerivedData" -destination 'generic/platform=macOS' \
    "SYMROOT=$PWD/build" "ARCHS=$arch" ONLY_ACTIVE_ARCH=NO \
    CODE_SIGNING_ALLOWED=NO build
app="$PWD/build/$configuration/MetaZ.app"
# Inject publisher keys after compilation, before signing; never put them in build arguments.
METAZ_PROVIDER_KEYS_FILE="$provider_keys_file" bash Scripts/configure-providers.bash "$app"
# Update feeds belong to the publisher of a signed build, not to the original fork.
/usr/libexec/PlistBuddy -c 'Delete :SUFeedURL' "$app/Contents/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c 'Delete :SUPublicEDKey' "$app/Contents/Info.plist" 2>/dev/null || true
if [[ -n "${METAZ_UPDATE_FEED_URL:-}" || -n "${METAZ_UPDATE_PUBLIC_KEY:-}" ]]; then
    [[ "${METAZ_UPDATE_FEED_URL:-}" == https://* && -n "${METAZ_UPDATE_PUBLIC_KEY:-}" ]] || {
        echo 'Set both METAZ_UPDATE_FEED_URL (HTTPS) and METAZ_UPDATE_PUBLIC_KEY (Ed25519).' >&2; exit 2;
    }
    /usr/libexec/PlistBuddy -c 'Delete :SUFeedURL' "$app/Contents/Info.plist" 2>/dev/null || true
    /usr/libexec/PlistBuddy -c 'Delete :SUPublicEDKey' "$app/Contents/Info.plist" 2>/dev/null || true
    /usr/libexec/PlistBuddy -c "Add :SUFeedURL string $METAZ_UPDATE_FEED_URL" "$app/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Add :SUPublicEDKey string $METAZ_UPDATE_PUBLIC_KEY" "$app/Contents/Info.plist"
fi
# Sign leaf executables, then nested bundles, then the outer app. Do not use --deep to sign.
sign_args=(--force --sign "$identity")
if [[ "$identity" != - ]]; then sign_args+=(--timestamp --options runtime); fi
while IFS= read -r -d '' item; do
    case "$item" in
        */Contents/MacOS/*|*/Versions/*/Sparkle|*/Versions/*/MetaZKit) continue ;;
        *.scpt) codesign "${sign_args[@]}" "$item"; continue ;;
    esac
    if file -b "$item" | /usr/bin/grep -q 'Mach-O'; then
        codesign "${sign_args[@]}" "$item"
    fi
done < <(find "$app/Contents" -type f -print0)
while IFS= read -r -d '' item; do
    codesign "${sign_args[@]}" "$item"
done < <(find "$app/Contents" -depth -type d \( -name '*.framework' -o -name '*.app' -o -name '*.xpc' -o -name '*.mzactions' -o -name '*.mzdataprovider' -o -name '*.mzsearchprovider' -o -name '*.scptd' \) -print0)
# Third-party plugins are a supported feature; permit loading separately signed plugins.
codesign "${sign_args[@]}" --entitlements App/MetaZ.entitlements "$app"
codesign --verify --deep --strict --verbose=2 "$app"
for requested in $arch; do lipo "$app/Contents/MacOS/MetaZ" -verify_arch "$requested"; done
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
archive_base="$PWD/build/$configuration/MetaZ-$version"
if [[ $make_dmg == 1 ]]; then
    dmg="$archive_base.dmg"
    bash Scripts/create-dmg.bash "$app" "$dmg"
    bundle_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")
    dmg_sign_args=(--force --sign "$identity" --identifier "$bundle_id.dmg")
    if [[ "$identity" != - ]]; then dmg_sign_args+=(--timestamp); fi
    codesign "${dmg_sign_args[@]}" "$dmg"
    codesign --verify --strict --verbose=2 "$dmg"
fi
if [[ -n "$profile" ]]; then
    zip="$archive_base.zip"
    if [[ $make_dmg == 1 ]]; then
        # Notarize the outer container; Apple also issues a ticket for its app.
        submission="$dmg"
    else
        ditto -c -k --keepParent "$app" "$zip"
        submission="$zip"
    fi
    xcrun notarytool submit "$submission" --keychain-profile "$profile" --wait
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
    if [[ $make_dmg == 1 ]]; then
        xcrun stapler staple "$dmg"
        xcrun stapler validate "$dmg"
        codesign --verify --strict --verbose=2 "$dmg"
    fi
    ditto -c -k --keepParent "$app" "$zip"
fi
printf '\nBuilt and signed: %s\n' "$app"
if [[ $make_dmg == 1 ]]; then printf 'Disk image: %s\n' "$dmg"; fi
if [[ $launch == 1 ]]; then open "$app"; fi
