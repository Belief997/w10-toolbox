# 18_rv565 — ZMBV 编码实测笔记

围绕 `2610.35935v1.pdf`（RV565：ESP32-S3 上帧独立视频播放框架）做的宿主侧编码实验。
**只测编码端**（ffmpeg 在 PC 上把 MP4 转成 ZMBV），没有任何板上实测。

| 文件 | 说明 |
|---|---|
| `2610.35935v1.pdf` | RV565 论文：ESP32-S3 + ST7789 320×240 RGB565 + 40 MHz 4-wire SPI，帧独立、每帧独立 zlib |
| `1原音_rgb565le_30fps.avi` | 本笔记的主产物（35.25 MiB，2700 帧，无音频） |
| 本文件 | 测试记录与结论 |

## 一、结论速览

1. **ZMBV 在 ffmpeg 里没有任何私有 AVOption**，能调的只有 4 个通用字段：`pix_fmt`、
   `keyint_min`、`compression_level`、`me_range`。
2. **`-g` 完全无效**，关键帧间隔只认 `-keyint_min`（默认 25 帧）。`-q:v`/`-b:v`/`-threads` 也无效。
3. **ZMBV 是逐像素无损的**（已验证 framemd5 逐帧一致），参数只改体积、不改画质。
   画质只由 `pix_fmt` 决定。
4. 本片源上，**`pal8` + 自适应调色板（不抖动）是性价比最高的一档**：20.06 MiB / 40.7 dB，
   同体积下比 MJPEG 高约 10 dB。
5. `-pix_fmt pal8` 直转（固定 3:3:2）只有 **19.5 dB**，不要用。
6. **pal8 的调色板藏在 ZMBV 码流里，不在 AVI 头里**——自写解码器必须从关键帧 payload 取。
7. **zlib 在任何内容上都比行 RLE 小**，含 RLE 最擅长的纯色 UI（小 4.5 倍）；
   反方向上 RLE 最多膨胀 1.5×。RLE 的价值在解码 O(1) + 按行随机访问，不在压缩率。

## 二、测试环境与输入

| 项 | 值 |
|---|---|
| ffmpeg | 7.0.2-essentials_build（Windows，Git Bash） |
| 输入 | `../17_tts/ts/1原音.mp4` |
| 视频 | H.264 / yuv420p / 640×360 / 25 fps / 90 s / 350 kb/s |
| 音频 | AAC / 44.1 kHz / 立体声（本笔记全部输出均 `-an`） |
| 文件 | 4,756,387 B |

## 三、ZMBV 参数：哪些真生效

依据 `libavcodec/zmbvenc.c`（FFmpeg n7.0）三行关键代码：

```c
c->keyint = avctx->keyint_min;                                     // 184 行附近
if (avctx->compression_level >= 0) lvl = avctx->compression_level; // 371 行
c->urange = FFMIN(avctx->me_range, 63);                            // 368 行
switch (avctx->pix_fmt) { ... }                                    // 327 行
```

| 参数 | 默认 | 范围 | 作用 |
|---|---|---|---|
| `-pix_fmt` | 自动选 | `pal8` `rgb555le` `rgb565le` `bgr0` | 唯一决定画质的开关 |
| `-keyint_min` | 25 | 0 ～ ∞ | 关键帧间隔（**不是 `-g`**） |
| `-compression_level` | 9 | 0–9 | zlib/deflate 级别 |
| `-me_range` | 8 | 1–63 | 运动估计搜索半径 |

`bgr24` 只在编译时定义 `ZMBV_ENABLE_24BPP` 才可用，官方构建里没有。

### 实测：`-keyint_min` 与 `-compression_level`

3 s 切片（75 帧）、`bgr0`：

| 命令 | 关键帧数 | 大小 |
|---|---|---|
| 默认 | 3 | 683,000 B |
| `-g 10` | 3 | **683,000 B（与默认完全相同 → 无效）** |
| `-keyint_min 10` | 8 | 892,754 B |
| `-keyint_min 0` | 1 | 604,418 B |
| `-keyint_min 1` | 75 | 3,614,156 B |
| `-compression_level 0` | 3 | 9,579,182 B |
| `-compression_level 9` | 3 | 683,000 B |
| `-me_range 32` | 3 | 678,112 B（仅省 0.7%） |

另测：`-q:v 2` / `-q:v 31` / `-b:v 50k` 输出均为 683,000 B，**无效**；
`-threads` 无效（`Threading capabilities: none`）。

## 四、体积 × 画质主表（全部 30 fps、640×360、无音频、90 s）

**测量口径**（重要）：所有候选都解码→`bgr0`→与同一份**无损参考**
（`-r 30 -c:v zmbv -pix_fmt bgr0`，68.05 MiB）逐帧比 PSNR。同一口径下横向可比。

| 配置 | 大小 | 码率 | PSNR |
|---|---|---|---|
| **参考** `bgr0`（无损） | 68.05 MiB | 6342 kb/s | ∞ |
| ZMBV `rgb565le` ki25 l9 | 35.25 MiB | 3285 kb/s | **34.55** |
| ZMBV `rgb565le` ki0 l9 | 31.50 MiB | 2936 kb/s | 34.55 |
| ZMBV `rgb565le` ki1 l9（每帧独立） | 139.95 MiB | 13044 kb/s | 34.55 |
| ZMBV `rgb565le` ki25 l0 | 228.42 MiB | 21290 kb/s | 34.55 |
| ZMBV `pal8`（palettegen + `dither=none`） | **20.06 MiB** | 1870 kb/s | **40.69** |
| ZMBV `pal8`（直转，固定 3:3:2） | 12.11 MiB | 1129 kb/s | 19.53 |
| MJPEG `-q:v 2`（=1，已到头） | 60.18 MiB | 5609 kb/s | 33.73 |
| MJPEG `-q:v 5` | 36.82 MiB | 3432 kb/s | 32.92 |
| MJPEG `-q:v 10` | 24.77 MiB | 2309 kb/s | 31.63 |
| MJPEG `-q:v 15` | 19.40 MiB | 1808 kb/s | 30.60 |
| MJPEG `-q:v 20` | 16.39 MiB | 1528 kb/s | 29.78 |
| MJPEG `-q:v 25` | 14.56 MiB | 1357 kb/s | 29.12 |
| MJPEG `-q:v 31` | 13.04 MiB | 1215 kb/s | 28.46 |

## 五、读这张表的四个结论

1. **ZMBV 的参数是"体积旋钮"不是"画质旋钮"**。`rgb565le` 四行画质一模一样（34.55 dB），
   体积从 31.5 到 228.4 MiB。要改画质只能改 `pix_fmt`。
2. **同体积下 ZMBV 全面胜 MJPEG**：35 MiB 档 ZMBV 34.55 dB vs MJPEG q5 32.92 dB；
   20 MiB 档 ZMBV pal8 40.69 dB vs MJPEG q15 30.60 dB（差 10 dB）。
   原因是本片源以课件/字幕类平坦色块为主，256 色自适应调色板几乎能精确覆盖。
3. **ZMBV 的体积下限由 `pix_fmt` 决定，不由参数决定**。`rgb565le` 的下限是 31.5 MiB；
   想更小只能降到 `pal8`（12–20 MiB）。
4. **`pal8` 直转的 3:3:2 调色板不能用**（19.5 dB）。自适应调色板 + 不抖动是唯一正确用法。

> ⚠️ **抖动是负优化**：`paletteuse=dither=sierra2_4a` 把体积从 19.5 MiB 推到 27.1 MiB
> （25 fps 数据）——抖动引入的像素级噪声破坏了 ZMBV 的分块运动补偿。

## 六、帧率：25 → 30 fps 的代价

| | 25 fps | 30 fps |
|---|---|---|
| 帧数 | 2250 | 2700（+20%） |
| `rgb565le` 默认参数 | 34.24 MiB | 35.25 MiB（**+2.9%**） |
| PSNR | 34.6 dB（3 s 切片） | 34.55 dB（全片，基本不变） |

重复帧几乎全被判成零运动块，所以帧数 +20% 只带来 +2.9% 体积。**升帧率很便宜**。

## 七、pal8 深入

### 格式与内存布局

```
data[0]  索引平面   W×H 字节，每字节 0..255
data[1]  调色板     256×4 字节 = 1024 字节，每项 BGRA
```

同样 640×360 一帧：`pal8` 230,400 B ｜ `rgb565le` 460,800 B ｜ `bgr0` 921,600 B。

### ZMBV 里调色板怎么走

```c
palptr = (avctx->pix_fmt == AV_PIX_FMT_PAL8) ? (uint32_t *)p->data[1] : NULL;
chpal  = !keyframe && palptr && memcmp(palptr, c->pal2, 1024);
...
fl = (keyframe ? ZMBV_KEYFRAME : 0) | (chpal ? ZMBV_DELTAPAL : 0);
```

- **关键帧**：payload 开头先写 **768 字节 RGB 调色板**，再接整帧索引。
- **非关键帧**：调色板变了就写 **768 字节 XOR 增量调色板** + 置 `ZMBV_DELTAPAL`（flag bit 1）。
- `ZMBV_BLOCK = 16`，非关键帧按 16×16 块给运动矢量 + XOR 残差。
- 实测：编码→解码 2250 帧，索引平面**和调色板**逐帧 framemd5 完全一致 → pal8 走 ZMBV 无损。

### 坑：AVI 头里没有调色板

实测四种 pix_fmt 写出的 AVI 头：

```
f_pal8      w=640 h=360 bits=24 comp=ZMBV biClrUsed=1
f_pal8none  w=640 h=360 bits=24 comp=ZMBV biClrUsed=1
f_rgb565    w=640 h=360 bits=24 comp=ZMBV biClrUsed=0
f_bgr0      w=640 h=360 bits=24 comp=ZMBV biClrUsed=0
```

`biBitCount` **恒为 24**，pal8 的 `biClrUsed=1` 也是无效值。ffmpeg 自己能解（从 codec 推
pix_fmt），但自己写解码器时**必须从 ZMBV 关键帧 payload 起始的 768 字节取调色板**。

### 直转用的那张固定表（实测 dump）

```
idx 0   -> RGB(0,0,0)        idx 32  -> RGB(0,144,0)
idx 1   -> RGB(36,0,0)       idx 63  -> RGB(252,252,0)
idx 4   -> RGB(144,0,0)      idx 64  -> RGB(0,0,85)
idx 31  -> RGB(252,108,0)    idx 255 -> RGB(252,252,255)
```

标准 3:3:2：**R 8 级 / G 8 级 / B 4 级**（步长 36 / 36 / 85）。所以色带极重，19.5 dB。

## 八、zlib(DEFLATE) 与行 RLE 的对比

RV565 论文的每帧 payload 就是 **zlib Deflate**；而 `D:\RemotePrj\w08-previewer`
（HoneyGUI `imdc` 格式）用的是**行 RLE**。两者是端侧最常见的两种选择，这里用实测对比。

### 8.1 两者分别是什么

**DEFLATE**（RFC 1951）是两级流水：

```
原始字节
  ↓ LZ77：在 32 KB 滑动窗口里找重复串 → (长度≤258, 距离≤32768) 或字面量
  ↓ Huffman：对符号再做熵编码，短码给高频符号
```

封装差异：`raw deflate`（无壳，ZMBV/PNG 用）/ `zlib`（2 B 头 + Adler-32，共 6 B 开销）/
`gzip`（10 B 头 + CRC32）。`-1`~`-9` 调的是匹配搜索的贪心程度，`-0` 是 stored 不压缩。

**w08-previewer 的 RLE**（`D:\RemotePrj\w08-previewer\rle-codec.js`，`rleCompress()`）：

```
每行独立：  [len:1][像素:2B] [len:1][像素:2B] ...    len ∈ 1..255
文件布局：  8 B gui 头 + 12 B imdc 头 + (h+1)×4 偏移表 + 各行数据
```

三条硬约束：只压**同像素连续重复**、**逐行不能跨行**、**run ≤ 255**，且**每节点固定 3 字节**。

算法谱系上，这个 RLE 就是 **LZ77 的极端退化**：距离恒为 0、只留长度、且不做熵编码。
丢掉的恰好是压缩率的主要来源。

### 8.2 实测（320×240 RGB565，logo 为原尺寸 121×83）

| 样本 | 内容 | 原始 | RLE | 比值 | zlib-9 | 比值 | zlib 比 RLE 小 |
|---|---|---|---|---|---|---|---|
| `flatui` | 纯色块 UI（RLE 主场） | 153,600 | 2,040 | 0.013× | **455** | 0.003× | **4.5×** |
| `logo` | 扁平图标 121×83 | 20,086 | 16,488 | 0.82× | **2,456** | 0.12× | **6.7×** |
| `grad` | 水平渐变 | 153,600 | 23,040 | 0.15× | **6,574** | 0.043× | 3.5× |
| `ui` | 视频帧（抗锯齿文字） | 153,600 | 211,983 | **1.38×（膨胀）** | **24,831** | 0.16× | 8.5× |
| `photo` | 实拍照片 | 153,600 | 211,704 | **1.38×（膨胀）** | **47,401** | 0.31× | 4.5× |
| `noise` | 随机噪声（最坏情况） | 153,600 | 230,400 | **1.50×（膨胀）** | **153,656** | 1.00× | 1.5× |

**zlib 六战六胜**，包括 RLE 的教科书场景 `flatui`。

纯色区里 RLE 每 255 像素花 3 字节；deflate 一个 (长度=258, 距离=1) 的匹配总共约 2 bit，
差 12 倍。反方向上，RLE 的节点固定 3 字节，无重复时比原始 2 字节/像素还大，**上限 1.5×**；
而 zlib 在噪声上只多 0.04%。

### 8.3 压缩级别：6 级基本等于 9 级

| 样本 | zlib-1 | zlib-6 | zlib-9 |
|---|---|---|---|
| `ui` | 31,586 | 25,444 | 24,831 |
| `photo` | 56,658 | 47,482 | 47,401 |
| `grad` | 14,313 | 6,576 | 6,574 |
| `noise` | 153,656 | 153,656 | 153,656 |

**6 级和 9 级差不到 1%，1 级要差 20% 左右（渐变差一倍以上）**。端侧批量转码用 `-6` 就够，省时间。

### 8.4 窗口大小：32 KB 窗口的收益是实打实的

| 样本 | `windowBits=15`（32 KB） | `windowBits=9`（512 B） | 代价 |
|---|---|---|---|
| `ui` | 24,831 | 31,720 | +28% |
| `photo` | 47,401 | 58,973 | +24% |
| **`grad`** | **6,574** | **20,870** | **+217%** |

渐变这种"跨行强相关"的内容对窗口最敏感。窗口缩到 512 B，行与行的匹配全部丢失。
32 KB 窗口对 SRAM 只有几百 KB 的 MCU 是真成本——这正是 RV565 论文要面对的问题。

### 8.5 行随机访问非常贵

HoneyGUI 用 `(h+1)×4` 偏移表买到「按行 O(1) 寻址」，代价是把每行单独压：

| 样本 | 单流 deflate | 每行单独压 | 代价 |
|---|---|---|---|
| `flatui` | 455 | 4,880 | 10.7× |
| `grad` | 6,574 | 29,862 | 4.5× |
| `ui` | 24,831 | 40,193 | +62% |

### 8.6 结论：不是同一维度的竞争

| | HoneyGUI 行 RLE | zlib / DEFLATE |
|---|---|---|
| 压缩率（本测） | 0.013× ～ **1.50×** | 0.003× ～ 1.00× |
| 最坏情况 | **膨胀 50%** | 不膨胀 |
| 解码状态 | **O(1)，无窗口无表** | 32 KB 窗口（可缩到 512 B）+ Huffman 表 |
| 解码代码量 | 几十行，可逐行 DMA 搬运 | inflate 数 KB + 建表 |
| 随机访问 | **按行 O(1)** | 单流，只能从头解 |
| 编码复杂度 | 一趟扫描 | 匹配搜索 + 建树 |

**HoneyGUI 选 RLE 的理由不是压缩率**，而是：(a) 素材是纯色 UI 图标，膨胀风险不出现；
(b) 按行 O(1) 寻址支持局部刷新；(c) 解码能在 DMA 上流水，内存峰值只有一行。

**RLE 的翻车条件**：素材里一旦有照片、抗锯齿文字、渐变或抖动过的图，压缩率从 0.01× 掉到 1.4×，
比不压缩还差。

> ⚠️ **`rle-codec.js` 里有个自我打架的设计**：`floydSteinbergDitherRGB()`（第 66 行）
> 在 RGB565 量化前做误差扩散，而抖动的本质就是**制造像素级噪声**——正是把 RLE 从 0.01×
> 推向 1.4× 的那种内容。开抖动和开 RLE 应该二选一。

### 8.7 如果要改 RLE，按性价比排序

1. **编码前判一次体积**：压缩后比原始大就退回落 `compress=false` 的原始像素存储。
   改动最小，直接消掉 1.5× 膨胀这个最大风险点。
2. 节点长度从 1 字节扩到 2 字节，run 上限 255 → 65535，纯色区节点数降到 1/257。
3. 真要压缩率就换 zlib，代价是 32 KB 窗口 + inflate 代码；可先用 `windowBits=9`（512 B）
   过渡，渐变类内容会多花 2 倍体积。
4. 抖动与 RLE 二选一。

复现：

```bash
cd /d/RemotePrj/w08-previewer
node -e "
const R=require('./rle-codec.js'), fs=require('fs'), zlib=require('zlib')
const buf=fs.readFileSync('<样本>.raw'), W=320, H=240
console.log('RLE', R.rleCompress(new Uint8Array(buf),W,H,2).compressed.length)
console.log('zlib-9', zlib.deflateSync(buf,{level:9}).length)
"
```

## 九、解码侧（定性，未做板上实测）

- ZMBV 解码 = inflate + 16×16 块拷贝，无 IDCT、无 Huffman；MJPEG 需要 Huffman + IDCT。
- `compression_level` 越高，压缩后长度越短，**inflate 反而越快**——9 级既省体积又省解码时间。
- 本机（x86）解码 2700 帧 utime：ZMBV 1.61 s vs MJPEG 1.48 s。**这两个数字不可外推**到
  ESP32-S3：x86 上 libjpeg 走 SIMD，MCU 上没有。
- `pal8` 解码每像素多一次 LUT 查表（index → RGB565），换 4 倍存储和读带宽。

## 十、测量方法与可信度

| 档 | 说明 |
|---|---|
| **实测** | 第三、四、六、七、八节所有体积数字、关键帧数、帧率影响、AVI 头字段、调色板 dump、framemd5 比对、RLE 与 zlib 的体积对比 |
| **实测（相对）** | 第四节 PSNR。口径统一为"解码→bgr0 vs 无损 bgr0 参考"，横向可比，但**绝对值受 swscale 色彩转换路径影响**，不宜与其他论文/工具的数字直接比 |
| **推断** | 第九节解码侧定性结论 |
| **未做** | 板上帧率/CPU/内存、`me_range` 在复杂运动画面上的收益、pal8 的逐帧调色板（ffmpeg 滤镜只产全局调色板，`chpal` 实测恒为 false） |

### 一次口径修正记录

初版 PSNR 是把候选文件直接和原 MP4 比（`[0:v][1:v]psnr` 不指定格式），得到
`rgb565 43.34 dB / pal8 35.71 / pal8直转 28.59`。后续加 `format=bgr0` 后发现同一对文件
会给出 13.89 dB——说明两条色彩转换路径不一致。**现全部改用统一的无损参考重测**，
上表为修正后的数字（`rgb565 34.55 / pal8 40.69 / pal8直转 19.53`）。
教训：跨 pix_fmt 比 PSNR 必须先固定参考和转换路径。

## 十一、ZMBV 编码复现

```bash
IN="../17_tts/ts/1原音.mp4"

# 无损参考（68 MiB，用于算 PSNR）
ffmpeg -y -i "$IN" -r 30 -c:v zmbv -pix_fmt bgr0 -an REF30.avi

# 主产物：rgb565le @30fps
ffmpeg -y -i "$IN" -r 30 -c:v zmbv -pix_fmt rgb565le \
       -keyint_min 25 -compression_level 9 -an "1原音_rgb565le_30fps.avi"

# 性价比最高的一档：pal8 + 自适应调色板 + 不抖动
ffmpeg -y -i "$IN" -vf "palettegen=max_colors=256" pal.png
ffmpeg -y -i "$IN" -i pal.png -r 30 \
       -lavfi "[0:v][1:v]paletteuse=dither=none" \
       -c:v zmbv -pix_fmt pal8 -an out_pal8.avi

# MJPEG 对照
ffmpeg -y -i "$IN" -r 30 -c:v mjpeg -q:v 5 -an out_mjpeg.avi

# PSNR（统一口径）
ffmpeg -i candidate.avi -i REF30.avi \
       -lavfi "[0:v]format=bgr0[a];[1:v]format=bgr0[b];[a][b]psnr" -f null -
```

## 十二、若要接到 RV565 的解码器上

RV565 论文里的格式是**每帧独立 zlib、RGB565 大端**。对应到 ZMBV：

- 帧独立 → `-keyint_min 1`（体积涨到 140 MiB，见第四节）
- 像素格式 → `-pix_fmt rgb565le`，但 RV565 容器是 **RGB565 大端**，需要逐像素字节交换
- ZMBV 自带 16×16 块运动补偿，比 RV565 的纯 deflate 更能压时间冗余
  （论文 Table 5：XOR 上一帧能省 46–80%，纯 deflate 只有 ≤1.1%）

这几条**尚未实测**，属于按论文描述做的推断。
