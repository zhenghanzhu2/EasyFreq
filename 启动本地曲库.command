#!/bin/zsh
cd -- "${0:A:h}" || exit 1
if curl --silent --fail --max-time 2 --output /dev/null http://127.0.0.1:18765/catalog; then
    echo '曲库服务已在运行。打开 iPhone 模拟器中的「轻松频率」，进入「声景 → 云端曲库」。'
    exit 0
fi
echo '打开模拟器中的「声景 → 云端曲库」。演示时请保留此终端窗口，按 Control-C 可停止服务。'
exec python3 scripts/serve_audio.py
