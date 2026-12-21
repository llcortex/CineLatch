#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077
resources="$(cd "$(dirname "$0")" && pwd)"
cd "$1"
mkdir -p speech
fetch(){
    if [ ! -f "$1" ] || ! echo "$3  $1" | shasum -a 256 -c - >/dev/null; then
        curl --proto '=https' --proto-redir '=https' -fsSL --retry 3 --connect-timeout 30 --speed-limit 512 --speed-time 90 "$2" -o "$1.download"
        echo "$3  $1.download" | shasum -a 256 -c -
        mv "$1.download" "$1"
    fi
}
echo 'Installing prebuilt editing tools…'
fetch micro.tar.bz2 https://conda.anaconda.org/conda-forge/osx-arm64/micromamba-2.10.0-0.tar.bz2 acef4eaab19ec2174ad5a449e5aad981ca326270db819502ff096a92fc31caa6
tar -xjf micro.tar.bz2 bin/micromamba
bin/micromamba create --no-rc -y -r "$PWD/cache" -p "$PWD/runtime-v1" -f "$resources/runtime.lock"
export PATH="$PWD/runtime-v1/bin:$PATH"
python -I -c 'import cv2,numpy; print(cv2.__version__)'
ffmpeg -version
ffprobe -version
whisper-cli --help
echo 'Downloading speech and face models…'
fetch face.onnx https://media.githubusercontent.com/media/opencv/opencv_zoo/main/models/face_detection_yunet/face_detection_yunet_2023mar.onnx 8f2383e4dd3cfbb4553ea8718107fc0423210dc964f9f4280604804ed2552fa4
fetch speech/turbo.bin https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo-q5_0.bin 394221709cd5ad1f40c46e6031ca61bce88931e6e088c188294c6d5a55ffa7e2
fetch speech/vad.bin https://huggingface.co/ggml-org/whisper-vad/resolve/main/ggml-silero-v6.2.0.bin 2aa269b785eeb53a82983a20501ddf7c1d9c48e33ab63a41391ac6c9f7fb6987
touch .ready-v1
