#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
ff="${FFMPEG:-ffmpeg}"
mkdir -p Build/Fixtures
titles=("GOLDEN GATE" "GRAND TETON" "BALLOON FIESTA" "SEA TURTLE" "MANHATTAN" "EARTHRISE")
i=0
: > Build/Fixtures/list.txt
for item in Build/Commons/{GoldenGate*,Grand_Teton*,Albuquerque*,Loggerhead*,Clouds*,NASA*}.jpg; do
  label=""
  if ((i == 4 || i == 0)); then
    label=",drawtext=fontfile=/System/Library/Fonts/Supplemental/Arial Bold.ttf:text='${titles[$i]}':x=54:y=h-97:fontsize=44:fontcolor=white:shadowx=1:shadowy=2:shadowcolor=black@0.8"
  fi
  "$ff" -loglevel error -y -loop 1 -framerate 24 -i "$item" -frames:v 96 -vf "scale=1280:720:force_original_aspect_ratio=increase,crop=1280:720,setsar=1,format=yuv420p$label" -c:v libx264 -preset veryfast -crf 18 -g 96 -an "Build/Fixtures/$i.mp4"
  echo "file '$i.mp4'" >> Build/Fixtures/list.txt
  i=$((i+1))
done
"$ff" -loglevel error -y -f concat -safe 1 -i Build/Fixtures/list.txt -movflags faststart -c copy Assets/旅行片段.mp4
ls -lh Assets/旅行片段.mp4
