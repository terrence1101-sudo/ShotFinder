#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
ff="${FFMPEG:-ffmpeg}"
folder=Build/Fixtures
mkdir -p "$folder"
if [[ ! -s "$folder/voice1.aiff" || ! -s "$folder/voice2.aiff" ]]; then
  say -v Tingting -r 160 -o "$folder/voice1.aiff" "我们明天早上去看日出。"
  say -v Tingting -r 168 -o "$folder/voice2.aiff" "请把蓝色的雨伞带回来。"
fi
for clip in "$folder"/voice{1,2}.aiff; do
  if [[ "$(stat -f %z "$clip")" -lt 15000 ]]; then echo "The speech fixture is empty." >&2; exit 1; fi
done
"$ff" -v error -nostdin -y -i Assets/旅行片段.mp4 -i "$folder/voice1.aiff" -i "$folder/voice2.aiff" \
  -filter_complex "[1:a]adelay=4600:all=1[a];[2:a]adelay=17300:all=1[b];[a][b]amix=inputs=2:normalize=0,apad=whole_dur=24[out]" \
  -map 0:v -map '[out]' -t 24 -c:v copy -c:a aac -b:a 128k -ar 44100 "$folder/无字幕测试.mp4"
"$ff" -v error -nostdin -y -i "$folder/无字幕测试.mp4" -f lavfi -i 'anoisesrc=c=pink:a=0.055:r=44100:d=24:s=171' \
  -filter_complex "[0:a][1:a]amix=inputs=2:normalize=0[out]" -map 0:v -map '[out]' -t 24 -c:v copy -c:a aac -b:a 128k "$folder/加噪测试.mp4"
"$ff" -v error -nostdin -y -display_rotation:v:0 90 -i Assets/旅行片段.mp4 -frames:v 96 -c copy "$folder/竖屏测试.mov"
"$ff" -v error -nostdin -y -f lavfi -i "color=c=blue:s=640x360:d=15:r=25" \
  -vf "drawbox=color=white:width=iw:height=ih:t=fill:enable='eq(n,100)'" -c:v libx264 -an "$folder/闪帧长镜.mp4"
"$ff" -v error -nostdin -y -f lavfi -i "color=c=black:s=640x360:d=4:r=25" \
  -vf "drawbox=color=white:width=iw:height=ih:t=fill:enable='between(n,25,49)',drawbox=color=red:width=iw:height=ih:t=fill:enable='gte(n,50)'" \
  -c:v libx264 -an "$folder/纯色切换.mp4"
"$ff" -v error -nostdin -y -i Assets/旅行片段.mp4 \
  -vf "scale=1664:936,crop=1280:720:x='192+185*sin(t*1.9)':y='108+90*cos(t*0.7)',format=yuv420p" \
  -c:v libx264 -preset veryfast -crf 21 -an "$folder/移动画面.mp4"
echo "Fixtures ready."
