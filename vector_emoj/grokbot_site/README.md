# grokbot_site — grokbot.yin.wiki 本地备份

<https://grokbot.yin.wiki/> 的整站离线备份。这个站点讲解一个**不用动画库、每帧程序化算出 SVG** 的
角色头像动画引擎：状态机与 clip 关键帧、弹簧、眨眼、球面上的眼睛、轮廓 morph、25 种头像形状、
3D 光泽，以及一个动画编辑器。`../designer/` 里的 HoneyGUI 表情移植（`tools/gen_grok_face_data.mjs`
→ `src/user/grok_face_data.c`）用的就是这里的 `js/vendor/grok-recipes.json`。

- **抓取时间**：2026-12-16（每个文件的 URL、大小、sha256 见 `_mirror_manifest.json`）
- **范围**：站点同域下能找到的全部文件，共 58 个，约 703 KiB（HTML 5、CSS 6、JS 44、JSON 2、SVG 1）
- **没有备份**：Google Fonts（Inter / JetBrains Mono）。它是第三方资源，离线时页面会退回系统字体，
  不影响任何算法和动画。

> ⚠️ **版权**：站点内容归原作者所有。按 `grok-recipes.json` 的 `meta` 字段，
> 动画数据（clips/states/表情/形状/常量）是从某个 App 的前端 bundle（`index.eager-platform-*.js`）
> 中提取的，原始版权应属于该 App 的所有者。本备份**仅供内部学习研究**，不要公开再分发，
> 也不要直接用进量产固件（与 `../designer/tools/gen_grok_face_data.mjs` 文件头的声明一致）。

## 离线打开

页面用的是 ES module 和 `fetch()`，**直接双击 html 打不开**（浏览器禁止 `file://` 下的模块加载），
要起一个本地静态服务器：

```bash
cd vector_emoj/grokbot_site
python -m http.server 8765 --bind 127.0.0.1
# 浏览器打开 http://127.0.0.1:8765/
```

## 内容地图

### 动作 / 表情的数据（核心）

| 文件 | 内容 |
|---|---|
| `js/vendor/grok-recipes.json` | ★ **全部动作和表情数据**：53 个状态（lifecycle 17 个、reactions 17 个、morphs 等）、28 个 clip（贝塞尔关键帧轨道）、9 种眼部表情（neutral/happy/surprised/sad/sleepy/squinted/calm/inspecting/confused）及别名、3 种 body 形状、9 组眼形参数、引擎常量（spring、durations、ease、gaze、runtime、eyes、glow、poke、morph 等）、布局 |
| `js/vendor/shape-data.json` | 25 个头像形状：轮廓路径、径向表、眼睛落座位置、凸包面积损失等 |

### 算法 / 引擎

| 文件 | 内容 |
|---|---|
| `js/vendor/grok-player.js` | ★ **播放引擎**（95 KB）：状态机、clip 播放、弹簧、眨眼、球面眼睛（欧拉角→四元数→3×3 矩阵→球面裁剪环）、morph 生成、拖尾、渲染器；数据全部从 `grok-recipes.json` 读取 |
| `js/lib.js` | 各教学 demo 共用的基础件 |
| `js/lib-shapes.js` | 形状系统的几何层（从原 bundle 移植） |
| `js/sections/spring.js` | 弹簧：半隐式欧拉积分 `v += (-2ζω·v - ω²·(x - target))·dt` |
| `js/sections/springs.js` | amount / swap / spin 三个弹簧的实测曲线 |
| `js/sections/clip.js` | clip 的三次贝塞尔关键帧与缓动预设 |
| `js/sections/blink.js` | 眨眼：clip 内嵌的 expression 事件 + 命令式 `blink()` |
| `js/sections/sphere.js` | 球面上的眼睛：平面贴眼 vs 球面投影 |
| `js/sections/morph.js` | 径向轮廓 morph：向 N 个角度发射线求交，得到 r(θ)，逐角度插值 |
| `js/sections/states.js` | 状态机演示（用 grok-player 原版引擎） |
| `js/sections/gallery.js` | 53 个状态的陈列馆，全部用真引擎实时播放 |
| `js/sections/svg-pipeline.js` | 每帧都是算出来的 SVG（属性面板实时显示） |
| `js/sections/shapes-*.js` | 形状流水线、图元实验室、环结构、眼睛落座、速查表、形状工作台 |
| `js/editor.js` | 动画编辑器（时间轴、关键帧、导出 clip/state JSON） |
| `js/glow.js` | 3D 光泽：同一几何，只改 `opts.glow` 的填充参数 |

### 页面

| 页面 | 标题 |
|---|---|
| `index.html` | 一个不用任何动画库的角色动画引擎（主讲解页） |
| `shapes.html` | 25 个头像形状，是怎么被造出来的 |
| `workshop.html` | 想加一个新形状，该动哪几行？ |
| `editor.html` | 动画编辑器 |
| `glow.html` | 头像的「3D 光泽」，其实只是一组 fill 参数 |

其余：`design-system/`（样式与页面外壳）、`js/i18n/`（中英文案）、`js/*-main.js`（各页面入口）。

## 怎么重新同步

```bash
python -I vector_emoj/grokbot_site/_tools/mirror.py https://grokbot.yin.wiki/ <新的空目录> --delay 0.4
# 加 --dry-run 只列清单、不写文件
```

`_tools/mirror.py` 只抓同域文件，从 HTML、JS（`import`/`export from`、`import()`、`fetch()`、
`new URL(..., import.meta.url)`）、CSS（`url()`、`@import`）里找引用，请求之间有间隔。
注意 `fetch()` 的相对路径按**页面**解析（不是按 JS 文件所在位置），脚本已经按这个规则处理。

抓取日志里会有 10 个 404，都不是漏抓：其中 5 个是正则把相对路径错拼了
（如 `js/js/vendor/...`，正确路径的文件都已抓到）；`index.toc.svg` 是 i18n 的键名；
`index.eager-platform-*.js` 和 `extract-recipes.mjs` 只出现在 `grok-recipes.json` 的来源说明里，
站点上本来就没有。

**校验**：备份后对全部 145 个本地引用做了静态解析（70 个 import、7 个 fetch、页面间链接等），
没有找不到的文件；起本地服务器逐个取回全部文件，字节数与清单一致。
