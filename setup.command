#!/bin/bash
set -eu
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
command -v brew >/dev/null || { echo "Install Homebrew and Apple command line tools first."; exit 1; }
brew install python@3.13 whisper-cpp
if ! ffmpeg -hide_banner -filters 2>/dev/null | grep -q ' ass '; then
    brew install ffmpeg-full
fi
python3.13 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
mkdir -p speech Projects
fetch(){
    if [ ! -f "$1" ]; then
        curl -fL --retry 3 "$2" -o "$1.download"
        echo "$3  $1.download" | shasum -a 256 -c -
        mv "$1.download" "$1"
    fi
}
fetch face.onnx https://media.githubusercontent.com/media/opencv/opencv_zoo/main/models/face_detection_yunet/face_detection_yunet_2023mar.onnx 8f2383e4dd3cfbb4553ea8718107fc0423210dc964f9f4280604804ed2552fa4
fetch speech/turbo.bin https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo-q5_0.bin 394221709cd5ad1f40c46e6031ca61bce88931e6e088c188294c6d5a55ffa7e2
fetch speech/vad.bin https://huggingface.co/ggml-org/whisper-vad/resolve/main/ggml-silero-v6.2.0.bin 2aa269b785eeb53a82983a20501ddf7c1d9c48e33ab63a41391ac6c9f7fb6987
bash build.sh
.venv/bin/python tests.py
open CineLatch.app
