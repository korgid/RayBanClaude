#!/usr/bin/env bash
# Builds what the meeting's own recognition needs (run by the build, on a Mac):
#   Engine/out/include        sherpa-onnx's C interface
#   Engine/out/ios/*.a        static libraries for the iPhone (linked into the app, see project.yml)
#   Engine/out/mac/*.dylib    the same engine for this Mac (the checks run the real model with it)
#   RayBanClaude/Resources/MeetingModel/   the SenseVoice model (240 MB, not in the repository)
# Everything is pinned: the engine by its tag, the model by its checksum.
set -euo pipefail
cd "$(dirname "$0")"

SHERPA_TAG=v2.0.4
MODEL=sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17
MODEL_SHA=c71f0ce00bec95b07744e116345e33d8cbbe08cef896382cf907bf4b51a2cd51
TOKENS_SHA=f449eb28dc567533d7fa59be34e2abca8784f771850c78a47fb731a31429a1dc
OUT="$PWD/out"
WORK="${ENGINE_WORK:-$PWD/work}"
RESOURCES="$PWD/../RayBanClaude/Resources/MeetingModel"
JOBS="$(sysctl -n hw.ncpu 2>/dev/null || echo 4)"

fetch() { # url, file – GitHub breaks off now and then
  for try in 1 2 3 4; do
    curl -fL --retry 3 -o "$2" "$1" && return 0
    echo "Download try $try failed: $1"; sleep 10
  done
  return 1
}

mkdir -p "$OUT/ios" "$OUT/mac" "$OUT/samples" "$WORK" "$RESOURCES"

if [ ! -f "$RESOURCES/sensevoice.int8.onnx" ] || [ ! -f "$OUT/samples/ko.wav" ]; then
  fetch "https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/$MODEL.tar.bz2" "$WORK/model.tar.bz2"
  tar xjf "$WORK/model.tar.bz2" -C "$WORK" "$MODEL/model.int8.onnx" "$MODEL/tokens.txt" "$MODEL/test_wavs/ko.wav"
  cp "$WORK/$MODEL/model.int8.onnx" "$RESOURCES/sensevoice.int8.onnx"
  cp "$WORK/$MODEL/tokens.txt" "$RESOURCES/sensevoice-tokens.txt"
  cp "$WORK/$MODEL/test_wavs/ko.wav" "$OUT/samples/ko.wav"
  rm -rf "$WORK/model.tar.bz2" "$WORK/$MODEL"
fi
echo "$MODEL_SHA  $RESOURCES/sensevoice.int8.onnx" | shasum -a 256 -c -
echo "$TOKENS_SHA  $RESOURCES/sensevoice-tokens.txt" | shasum -a 256 -c -

if [ -f "$OUT/ios/libsherpa-onnx.a" ] && [ -f "$OUT/ios/libonnxruntime.a" ] && [ -f "$OUT/mac/libsherpa-onnx-c-api.dylib" ] \
   && [ -f "$OUT/include/sherpa-onnx/c-api/c-api.h" ] && [ "$(cat "$OUT/version" 2>/dev/null)" = "$SHERPA_TAG" ]; then
  echo "Engine $SHERPA_TAG is already built"
  exit 0
fi

rm -rf "$WORK/sherpa-onnx"
for try in 1 2 3 4; do
  git clone --depth 1 --branch "$SHERPA_TAG" https://github.com/k2-fsa/sherpa-onnx "$WORK/sherpa-onnx" && break
  echo "Clone try $try failed"; rm -rf "$WORK/sherpa-onnx"; sleep 10
done
cd "$WORK/sherpa-onnx"

COMMON=(
  -DCMAKE_BUILD_TYPE=Release
  -DSHERPA_ONNX_ENABLE_PYTHON=OFF -DSHERPA_ONNX_ENABLE_BINARY=OFF -DSHERPA_ONNX_ENABLE_TESTS=OFF
  -DSHERPA_ONNX_ENABLE_CHECK=OFF -DSHERPA_ONNX_ENABLE_PORTAUDIO=OFF -DSHERPA_ONNX_ENABLE_JNI=OFF
  -DSHERPA_ONNX_ENABLE_C_API=ON -DSHERPA_ONNX_ENABLE_WEBSOCKET=OFF
)

echo "== iPhone (arm64), as in sherpa-onnx's build-ios.sh"
ORT_VERSION="$(grep -m1 'onnxruntime_version=' build-ios.sh | sed -E 's/.*:-([0-9.]+)\}.*/\1/')"
mkdir -p build-ios/ios-onnxruntime && cd build-ios
fetch "https://github.com/csukuangfj/onnxruntime-libs/releases/download/v${ORT_VERSION}/onnxruntime-ios-static-xcframework-${ORT_VERSION}.xcframework.zip" ort.zip
unzip -q -o ort.zip -d ios-onnxruntime && rm ort.zip
ORT="$PWD/ios-onnxruntime/onnxruntime.xcframework/ios-arm64"
export SHERPA_ONNXRUNTIME_LIB_DIR="$ORT"
export SHERPA_ONNXRUNTIME_INCLUDE_DIR="$ORT/onnxruntime.framework/Headers"
cmake -S .. -B build/os64 "${COMMON[@]}" \
  -DCMAKE_TOOLCHAIN_FILE=./toolchains/ios.toolchain.cmake -DPLATFORM=OS64 -DENABLE_BITCODE=0 -DENABLE_ARC=1 \
  -DENABLE_VISIBILITY=0 -DCMAKE_INSTALL_PREFIX=./install -DBUILD_SHARED_LIBS=OFF -DDEPLOYMENT_TARGET=13.0
cmake --build build/os64 -j "$JOBS"
cmake --build build/os64 --target install
libtool -static -o "$OUT/ios/libsherpa-onnx.a" build/os64/lib/*.a
cp "$ORT/onnxruntime.framework/onnxruntime" "$OUT/ios/libonnxruntime.a"
rm -rf "$OUT/include" && mkdir -p "$OUT/include/sherpa-onnx/c-api"
cp install/include/sherpa-onnx/c-api/c-api.h "$OUT/include/sherpa-onnx/c-api/"
lipo -info "$OUT/ios/libsherpa-onnx.a" "$OUT/ios/libonnxruntime.a"
unset SHERPA_ONNXRUNTIME_LIB_DIR SHERPA_ONNXRUNTIME_INCLUDE_DIR
cd ..

echo "== This Mac ($(uname -m)), for the checks"
cmake -S . -B build-mac "${COMMON[@]}" -DBUILD_SHARED_LIBS=ON -DCMAKE_OSX_ARCHITECTURES="$(uname -m)"
cmake --build build-mac -j "$JOBS" --target sherpa-onnx-c-api
find build-mac -name '*.dylib' -exec cp -a {} "$OUT/mac/" \;
ls -l "$OUT/mac"
test -f "$OUT/mac/libsherpa-onnx-c-api.dylib"

echo "$SHERPA_TAG" > "$OUT/version"
cd "$OUT/.." && rm -rf "$WORK/sherpa-onnx"
echo "Engine $SHERPA_TAG built"
