#!/bin/bash
# Downloads only pinned, public inputs. Verify every byte before installing.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -m)" != arm64 || "$(uname -s)" != Darwin ]]; then
  echo "This build targets Apple silicon Macs." >&2
  exit 1
fi
mkdir -p Build/downloads Vendor/{lib,Models,include,Notices}
digest() { shasum -a 256 "$1" | cut -d ' ' -f1; }
expected() { awk -v f="$1" '$2==f{print $1}' Vendor/SHA256SUMS; }
checked() { [[ -f "$1" && "$(digest "$1")" == "$2" ]]; }
retrieve() {
  local source_url="$1" dest="$2" wanted="$3" part
  [[ "${#wanted}" == 64 ]] || { echo "Missing checksum for $dest" >&2; exit 1; }
  if checked "$dest" "$wanted"; then printf 'Verified  %s\n' "$dest"; return; fi
  if [[ -e "$dest" || -L "$dest" ]]; then
    echo "Different local file at $dest. Move it aside before retrying." >&2
    exit 1
  fi
  part="Build/downloads/$(basename "$dest").part"
  printf 'Download  %s\n' "$dest"
  if ! checked "$part" "$wanted"; then
    curl --proto '=https' --proto-redir '=https' -fLsS --retry 3 --connect-timeout 20 --max-time 1800 "$source_url" -o "$part"
  fi
  checked "$part" "$wanted" || { echo "Checksum mismatch  $dest" >&2; exit 1; }
  mv "$part" "$dest"
}
get() { retrieve "$1" "$2" "$(expected "$2")"; }
github=https://raw.githubusercontent.com
hugging=https://huggingface.co
clip="$hugging/felixdu/chinese-clip-vit-base-patch16-onnx/resolve/47080d16c631d8416d2e6b155c59f8fd2c322e98"
voice="$hugging/csukuangfj/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17/resolve/2365baeacb507f821a0c8120fcee3d484dba7a07"
silero="$github/snakers4/silero-vad/446da2ad95fc90d67a3b12e12ea3f5410b9b3ec4"
ort="$github/microsoft/onnxruntime/v1.28.2"
sherpa="$github/k2-fsa/sherpa-onnx/v2.0.4"
sense="$github/FunAudioLLM/SenseVoice/18686787e9fef748ef4c36786323e47b020b820a"
get "$github/OFA-Sys/Chinese-CLIP/31863c707501bf1605d36842f43deb78793dbc5d/MIT-LICENSE.txt" Vendor/Notices/Chinese-CLIP.txt
get "$ort/LICENSE" Vendor/Notices/ONNXRuntime.txt
get "$ort/ThirdPartyNotices.txt" Vendor/Notices/ONNXRuntime-ThirdParty.txt
get "$sense/LICENSE" Vendor/Notices/SenseVoice.txt
get "$sense/MODEL_LICENSE.md" Vendor/Notices/SenseVoiceSmall-model.md
get "$voice/LICENSE" Vendor/Notices/sherpa-model.txt
get "$sherpa/LICENSE" Vendor/Notices/sherpa-onnx.txt
get "$silero/LICENSE" Vendor/Notices/silero-vad.txt
for header in onnxruntime_c_api.h onnxruntime_ep_c_api.h onnxruntime_error_code.h; do
  get "$ort/include/onnxruntime/core/session/$header" "Vendor/include/$header"
done
get "$sherpa/sherpa-onnx/c-api/c-api.h" Vendor/include/sherpa.h
runtime=sherpa-onnx-v2.0.4-osx-arm64-shared-lib
for name in libonnxruntime.dylib libsherpa-onnx-c-api.dylib; do
  dest="Vendor/lib/$name"
  sum="$(expected "$dest")"
  if ! checked "$dest" "$sum"; then
    if [[ -e "$dest" || -L "$dest" ]]; then echo "Different library at $dest" >&2; exit 1; fi
    retrieve "https://github.com/k2-fsa/sherpa-onnx/releases/download/v2.0.4/$runtime.tar.bz2" Build/downloads/runtime.tar.bz2 '9a4eed2cc5315d1de1edd5bba8c826605f1c2e319410c50c900f1b5df172751c'
    tar -xOf Build/downloads/runtime.tar.bz2 "$runtime/lib/$name" > "Build/downloads/$name.part"
    checked "Build/downloads/$name.part" "$sum" || { echo "Invalid library $name" >&2; exit 1; }
    mv "Build/downloads/$name.part" "$dest"
    chmod 755 "$dest"
  fi
done
get "$hugging/OFA-Sys/chinese-clip-vit-base-patch16/resolve/36e679e65c2a2fead755ae21162091293ad37834/vocab.txt" Vendor/Models/vocab.txt
get "$voice/tokens.txt" Vendor/Models/tokens.txt
get "$silero/src/silero_vad/data/silero_vad.onnx" Vendor/Models/silero_vad.onnx
get "$voice/model.int8.onnx" Vendor/Models/sensevoice.onnx
get "$clip/cn_clip_vision.onnx" Vendor/Models/cn_clip_vision.onnx
get "$clip/cn_clip_text.onnx" Vendor/Models/cn_clip_text.onnx
shasum -a 256 -c Vendor/SHA256SUMS
echo "Dependencies ready. Next, run bash Tools/build.sh."
