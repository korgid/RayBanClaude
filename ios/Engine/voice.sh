#!/usr/bin/env bash
# Fetches the app's own voice (Supertonic 3, int8, 145 MB, not in the repository) and gives its files the names
# `NaturalVoice.swift` looks for. Pinned by the checksum of the archive. Terms: Resources/Voice/supertonic-LICENSE.txt
set -euo pipefail
cd "$(dirname "$0")"

MODEL=sherpa-onnx-supertonic-3-tts-int8-2026-05-11
ARCHIVE_SHA=82fa96f91c4ef8abaae3a14a3f4153facf88bed821d1f7331cec2700f432c427
RESOURCES="$PWD/../RayBanClaude/Resources/VoiceModel"
NAMES=(duration_predictor.int8.onnx:duration.onnx text_encoder.int8.onnx:text.onnx vector_estimator.int8.onnx:estimator.onnx
       vocoder.int8.onnx:vocoder.onnx tts.json:tts.json unicode_indexer.bin:indexer.bin voice.bin:voices.bin)

complete=yes
for pair in "${NAMES[@]}"; do [ -s "$RESOURCES/supertonic-${pair#*:}" ] || complete=no; done
if [ "$complete" = yes ]; then echo "The voice is already there"; exit 0; fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
for try in 1 2 3 4; do
  curl -fL --retry 3 -o "$WORK/voice.tar.bz2" "https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/$MODEL.tar.bz2" && break
  echo "Download try $try failed"; sleep 10
done
echo "$ARCHIVE_SHA  $WORK/voice.tar.bz2" | shasum -a 256 -c -
tar xjf "$WORK/voice.tar.bz2" -C "$WORK"
mkdir -p "$RESOURCES"
for pair in "${NAMES[@]}"; do cp "$WORK/$MODEL/${pair%%:*}" "$RESOURCES/supertonic-${pair#*:}"; done
ls -l "$RESOURCES"
