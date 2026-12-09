#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/tests
Tests/ProviderConfigTests.sh
xcrun clang -fno-objc-arc -fblocks -framework Foundation -I App/src \
    App/src/MZSubtitleFile.m Tests/SubtitleTests.m -o build/tests/subtitles
xcrun clang -fno-objc-arc -fblocks -framework Foundation -I App/src \
    -framework AVFoundation -Wno-deprecated-declarations App/src/MZSubtitleFile.m Tests/SubtitlePairingTests.m -o build/tests/subtitle-pairing
build/tests/subtitle-pairing
if command -v ffmpeg >/dev/null && command -v ffprobe >/dev/null; then
    work=$(mktemp -d "$PWD/build/tests/media.XXXXXX")
    printf '1\n00:00:00,000 --> 00:00:01,000\nHello\n' > "$work/subtitles.srt"
    ffmpeg -v error -f lavfi -i color=c=black:s=64x64:d=2 -i "$work/subtitles.srt" \
        -map 0:v -map 1:s -c:v libx264 -c:s mov_text -metadata:s:s:0 language=eng \
        -movflags +faststart "$work/source.mp4"
    build/tests/subtitles "$work/source.mp4"
    # Demuxed packet hashes prove media payload and timing are preserved.
    for input in "$work/source.mp4" "$work/source.mp4.forced.mp4"; do
        ffprobe -v error -show_packets -show_data_hash sha256 -of json "$input" > "$input.packets.json"
    done
    cmp "$work/source.mp4.packets.json" "$work/source.mp4.forced.mp4.packets.json"
    echo 'Real MP4 packet hashes and timestamps are unchanged.'
    for layout in front end; do
        movflags=0; if [[ "$layout" == front ]]; then movflags=+faststart; fi
        ffmpeg -v error -f lavfi -i color=c=black:s=64x64:d=2 -i "$work/subtitles.srt" -i "$work/subtitles.srt" -f lavfi -i sine=duration=2 \
            -map 0:v -map 3:a -map 3:a -map 1:s -map 2:s -c:v libx264 -c:a aac -c:s mov_text \
            -metadata:s:a:0 language=eng -metadata:s:a:1 language=fra \
            -metadata:s:s:0 language=eng -metadata:s:s:1 language=eng \
            -movflags "$movflags" "$work/pair-$layout.mp4"
        build/tests/subtitle-pairing "$work/pair-$layout.mp4"
        for input in "$work/pair-$layout.mp4" "$work/pair-$layout.mp4.paired.mp4"; do
            ffprobe -v error -show_packets -show_data_hash sha256 -of json "$input" > "$input.packets.json"
        done
        cmp "$work/pair-$layout.mp4.packets.json" "$work/pair-$layout.mp4.paired.mp4.packets.json"
    done
    echo 'Real MP4 pairing preserves packet hashes and timestamps with moov before/after media.'
else
    build/tests/subtitles
fi
if [[ -d build/Release/MetaZKit.framework ]]; then
    xcrun clang -fno-objc-arc -fblocks -framework Cocoa -framework MetaZKit -I App/src -F build/Release \
        App/src/MZMetaSearcher.m Tests/SearchRankingTests.m -o build/tests/search-ranking
    DYLD_FRAMEWORK_PATH="$PWD/build/Release" build/tests/search-ranking
    xcrun clang -fno-objc-arc -fblocks -Wno-deprecated-declarations -framework Cocoa -framework MetaZKit \
        -I Plugins/AtomicParsley/src -F build/Release \
        Plugins/AtomicParsley/src/APWriteManager.m Tests/WriteProgressTests.m -o build/tests/write-progress
    progress_inputs=()
    if [[ -n "${work:-}" ]]; then progress_inputs+=("$work/source.mp4"); fi
    DYLD_FRAMEWORK_PATH="$PWD/build/Release" build/tests/write-progress "${progress_inputs[@]}"
    xcrun clang -fno-objc-arc -fblocks -framework Cocoa -framework MetaZKit -I App/src -F build/Release \
        -Wl,-rpath,"$PWD/build/Release" \
        App/src/MZMetaLoader.m App/src/NSUserDefaults+KeyPath.m Tests/MetaLoaderTests.m \
        -o build/tests/meta-loader
    DYLD_FRAMEWORK_PATH="$PWD/build/Release" build/tests/meta-loader
    xcrun clang -fno-objc-arc -fblocks -framework Cocoa -I App/src -F build/Release \
        -framework MetaZKit App/src/MZSubtitleEditor.m Tests/SubtitleEditorTests.m \
        -o build/tests/subtitle-editor
    DYLD_FRAMEWORK_PATH="$PWD/build/Release" build/tests/subtitle-editor
    if [[ -n "${work:-}" && -d build/Release/MetaZ.app ]]; then
        xcrun clang -fno-objc-arc -fblocks -Wno-deprecated-declarations -framework Cocoa -framework AVFoundation -framework MetaZKit \
            -I App/src -F build/Release App/src/{MZSubtitleEditor,MZWriteQueue,MZWriteQueueStatus,NSUserDefaults+KeyPath}.m \
            Tests/SubtitleQueueTests.m -o build/tests/subtitle-queue
        DYLD_FRAMEWORK_PATH="$PWD/build/Release" build/tests/subtitle-queue "$work/pair-front.mp4" "$work/write-queue"
    fi
    xcrun swiftc -swift-version 5 -parse-as-library -module-cache-path build/tests/ModuleCache -F build/Release -framework MetaZKit \
        -Xlinker -rpath -Xlinker "$PWD/build/Release" \
        Plugins/TheTVDB3/src/{JSON,Token,Search,Plugin}.swift Tests/TVDBTests.swift \
        -o build/tests/tvdb
    DYLD_FRAMEWORK_PATH="$PWD/build/Release" build/tests/tvdb
    xcrun swiftc -swift-version 5 -parse-as-library -module-cache-path build/tests/ModuleCache -F build/Release -framework MetaZKit \
        -Xlinker -rpath -Xlinker "$PWD/build/Release" \
        Plugins/TheMovieDbNG/src/{JSON,Configuration,MovieSearch,TVSearch,Plugin}.swift Tests/TMDBTests.swift \
        -o build/tests/tmdb
    DYLD_FRAMEWORK_PATH="$PWD/build/Release" build/tests/tmdb
fi
