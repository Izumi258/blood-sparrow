牌桌树脂牌音效
================

生成工具：tools/synth_tile_audio.py（NumPy 离线程序合成，固定随机种子，不使用外部采样）
生成日期：2026-12-18
提示词版本：audio/音效生成提示词.md（SHA-256 8bbc528751154d14c90eea53bcd4832ea22719dde553fe35826cdce530e543b8；提交 8c3a6d1 引入）
重生成：在项目根目录运行 python tools/synth_tile_audio.py；默认写入本目录并重写 measurements.csv。

对应文件：8 个键 × 8 个 take（后缀 a–h），共 64 个 WAV。
  tile_select_a.wav … tile_select_h.wav    点选手牌：单次轻碰
  tile_draw_a.wav … tile_draw_h.wav        摸牌：高频轻触与落定（现为回退）
  tile_discard_a.wav … tile_discard_h.wav  打牌：硬树脂碰桌与低频余振（现为回退）
  tile_sort_a.wav … tile_sort_h.wav        理牌：不均匀的连续轻碰
  meld_a.wav … meld_h.wav                  吃/碰：三声紧凑连敲
  kan_a.wav … kan_h.wav                    杠：四张落下与补充敲击
  riichi_a.wav … riichi_h.wav              立直：点数棒轻点与滑移
  wall_a.wav … wall_h.wav                  洗牌：大量牌翻动碰撞

玩家实录牌声（2026-12-18 替换，优先于上面的合成 take）：
  tile_discard_rec.wav  出牌落桌。源自玩家提供的“打牌.wav”，裁掉头部 47 ms 静音与 1% 峰值以下的尾音，保留 65 ms 主碰与短余振，全长 0.095 s。
  tile_draw_rec.wav     摸牌靠到手牌。源自玩家提供的“摸牌.wav”，同样去头尾静音，保留两次轻触（约 55 ms 与 140 ms），全长 0.123 s。
  两者均由 .work 下的一次性脚本转成单声道 44.1 kHz、16-bit，逐文件峰值归一到 -3 dBFS，边缘 2 ms 淡入、10 ms 淡出；不改音高与节奏。
  audio/sfx.gd 的 TILE_RECORDED 指定这两条路径，命中时该键只用这一条（仍叠加原有的 ±1.5 dB 音量与音高随机）；文件缺失时回落到上表的 a–h 合成 take，再缺失则回落 audio/synth.gd 的合成音。

格式：单声道 / 44.1 kHz / 16-bit PCM WAV，逐文件峰值归一到 -3 dBFS。
指标：逐文件的时长、峰值、RMS、频谱质心、500 Hz 以下能量占比、起音时间见 measurements.csv。

授权说明：以上文件由上述脚本程序合成，不含真实录音样本；AI/工具生成素材的可商用范围取决于适用条款，发布前请确认。本目录不附加 CC0 等授权声明。

验证范围：做了格式、客观指标、波形与频谱检查；未做真人盲听。同键多个 take 由 audio/sfx.gd 的 play() 随机取用，并在每次播放时叠加轻微音高与 ±1.5 dB 音量随机（仅牌声，不改变 MIX 平均层次）；文件缺失或未导入时保留 audio/synth.gd 的合成音回退。
