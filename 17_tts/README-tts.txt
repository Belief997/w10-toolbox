跟读音频总览
============

稿件：temp/lecture.jpg（手写演讲稿 Mid-Autumn Festival），转录 temp/sentences.txt，18 句，约 105 词。

在线神经语音（edge-tts，微软 Edge 的 Read Aloud 同款）
  目录              音色                 语速     整篇     语速      带 0.8s 停顿
  tts-aria\         en-US-AriaNeural     -25%     64.1 s   98 wpm    80.6 s   ← 最慢，Aria 底子就慢
  tts-aria-fast\    en-US-AriaNeural     -10%     53.4 s  118 wpm    69.9 s   ← 慢而自然，推荐
  tts-neural\       en-US-EmmaNeural     -25%     49.6 s  127 wpm    66.7 s
  tts-neural-fast\  en-US-EmmaNeural     -10%     41.4 s  152 wpm    58.6 s   ← 正常语速，练熟后用

每个目录里：
  s01.mp3 … s18.mp3   一句一个文件（编号对应 index.txt）
  full.mp3            整篇连读
  full-pauses.mp3     整篇 + 每句之间 0.8 秒静音
  index.txt           编号 / 文件名 / 原文

音色样本（同一句，-10%）：temp/voice-samples/

本机 SAPI 版（对照用，音质明显差一截，慢放会糊）
  temp\tts\       Microsoft Zira Desktop，rate -2，full.wav 56.4 s
  temp\tts-slow\  Microsoft Zira Desktop，rate -4，full.wav 70.8 s
  temp\compare\   同一句不同采样率/语速的 A/B

重新生成
  powershell -File temp\make-neural.ps1 -Voice 'en-US-AvaNeural' -Rate '-15%' -OutDir temp\tts-ava
  powershell -File temp\make-pauses.ps1 -Dir temp\tts-ava

注意
  · 在线合成：句子文本会发到微软的语音服务。
  · 依赖：pip install edge-tts（已装在 Python 3.12）。
  · 停顿版用 ffmpeg 拼接（12_h264_bw/mvtool/ff/bin），重编码过保证时间戳单调。
  · 原文按手稿原样保留："my family get together"（语法上是 gets）、
    "Nancheng School"/"Qin Ziyi"（专有名词）、"favourite"（英式拼写，读 /ˈfeɪvərɪt/）。
