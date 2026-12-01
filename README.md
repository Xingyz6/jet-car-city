# 喷气小汽车 / Jet Car City

一辆会喷气的小汽车，在一座低多边形城市里开车、起飞、悬停、随便逛。
Godot 4.7 单工程，桌面端（macOS / Windows）可直接运行。

![凯旋门](docs/screenshots/01-gate.png)

| | |
|---|---|
| ![街景](docs/screenshots/02-street.png) | ![空中](docs/screenshots/03-aerial.png) |

## 这是什么

可以随便逛，也可以按 `M` 开一局空中计时赛。城市是程序化生成的：街区、公园、空地、海、远山，
加上几座按真实比例简化建模的地标；建筑与街道道具来自 Kenney 的 CC0 素材包。
个人业余作品，**禁止商用**（见 [许可证](#许可证)）。

## 操作

| 键 | 作用 |
|---|---|
| `W A S D` / 方向键 | 开车 |
| `空格` | 喷气起飞（按住上升，松开滑翔下降） |
| `F` | 悬停：锁定当前高度，耗电极低（约为喷气的 1/25），再按 `F` 或空格解除 |
| `Shift` | 额外加速（更耗能） |
| `C` | 第三人称 / 车内视角 |
| 按住 `Q` + `WASD` | 相机原地转头环顾（此时 `WASD` 不开车），`Z` 回正 |
| `R` | 回到起点（计时赛中则回到发车点重开） |
| `M` | 空中计时赛：从凯旋门南侧发车，按顺序穿光环 |
| `Backspace` | 退出计时赛，回到自由驾驶 |
| `V` | 切换车身颜色（天蓝 / 珊瑚 / 珍珠白 / 薄荷） |
| `T` | 切换天色：白天 / 日落 / 夜晚 |
| `N` | 静音 / 恢复（含音乐和音效） |
| `F3` / `F4` / `F11` / `Esc` | 帧率 / 画质（最高→高→标准→低）/ 全屏 / 暂停 |

开局先进入标题画面，可以选择自由驾驶、计时赛，或在设置里调画质、音量、音乐和转向灵敏度。`Esc` 暂停，暂停菜单里可以继续、改设置或退出。

地面 1.35 m 以内的矮台阶可以直接开上去；从楼上掉下来也能在空中点火。

## 空中计时赛

按 `M`（手机右上角「计时赛」）从凯旋门南侧倒计时发车。城里有 12 个光环，
按金色光环和光柱的顺序飞：凯旋门、市中心、高架、螺旋、150 m 观景台、世贸双塔之间、
东方明珠、圣母院、海面，再返回终点。当前用时和最佳成绩显示在画面上方，
最佳时间写在本机 `user://time_trial.cfg`，不联网。`R` 重开，`Backspace` 退出。

画质默认在独立显卡上是「最高」（SDFGI、SSAO、SSIL、SSR、体积雾、辉光、ACES、软阴影）。
核显默认「高」，软件渲染默认「高」且不开 SDFGI。帧率低于约 48 会自动降一级，`F4` 可手动锁定。

## 城里有什么

![三栋地标](docs/screenshots/05-landmarks.png)

*巴黎圣母院 · 东方明珠 · 世贸中心双塔 —— 从 150 米高空看过去*

- **「繁华世界」凯旋门**：出生点正前方第一个十字路口，大理石拱门，门洞 26 m，两面题字
- **巴黎圣母院**、**纽约世贸中心双塔**（417 m，北塔天线 526 m）、**东方明珠**（468 m）
- **高架桥 + 螺旋坡道**：可一路开上 150 m 观景台
- **街道**：店面招牌、雨棚、楼顶广告牌、行道树；还有海、公园、空地（水泥管和秋千）、云

## 运行

**直接玩**：到 [Releases](../../releases) 下载
- macOS：`JetCarCity-vX.Y-mac.dmg` → 把 app 拖进「应用程序」→ 首次右键「打开」
- Windows：`JetCarCity-vX.Y-Windows.zip` → 解压后双击 `JetCarCity.exe`（无签名，SmartScreen 选「更多信息 → 仍要运行」；黑屏就试 `run-compat-mode.bat`）

**macOS 打不开？**
- 提示「无法验证开发者」/「Apple 无法检查 App」→ 正常的（个人作品，没做苹果公证）。放行一次即可：
  1. 先把 `喷气小汽车.app` 拖进「应用程序」，双击一次，看到提示点「完成」
  2. 打开**系统设置 → 隐私与安全性**，向下滚到「安全性」
  3. 会看到「已阻止使用"喷气小汽车"」，点 **仍要打开**，输入开机密码
  - ⚠️ macOS 15 起苹果取消了「右键 → 打开」的绕过方式；`xattr` 命令行方法在部分系统上也不生效，以系统设置为准
- 提示「"喷气小汽车"已损坏，无法打开」→ 说明你手上是 v0.3 早期未签名的包，重新下载最新包即可

**Windows**：SmartScreen 选「更多信息 → 仍要运行」；黑屏就试 `run-compat-mode.bat`

**自己构建**：装 [Godot 4.7.2](https://godotengine.org/) 与对应导出模板，然后

```bash
G=/Applications/Godot.app/Contents/MacOS/Godot   # 换成你的路径
$G --headless --path . --import
$G --headless --path . --export-release "macOS"   "build/喷气小汽车.app"
$G --headless --path . --export-release "Windows" "build/JetCarCity.exe"
```

`--export-release` 的 preset 名见 `export_presets.cfg`（`macOS` / `Windows`）。

## 工程结构

场景几乎全部由代码搭建，`.tscn` 里只有一个根节点：

| 文件 | 作用 |
|---|---|
| `scripts/main.gd` | 组装世界、输入分发、预热、各种自检模式（`--bench` `--shot=` `--probe` `--hover` 等） |
| `scripts/car.gd` | 车辆物理、能量、喷口火焰、音效、自动上台阶、悬停 |
| `scripts/camera_rig.gd` | 双视角相机、防穿墙、自由转头 |
| `scripts/city.gd` | 程序化城市 + 地标 + 高架 + 街道细节 |
| `scripts/hud.gd` | 旧界面（帧率与画质提示仍在这里） |
| `scripts/polish.gd` | 音乐、音效总线、标题/暂停菜单、镜头手感的入口 |
| `scripts/hud_modern.gd` | 时速表、能量、计时分段、光环方向和小地图 |
| `scripts/game_menu.gd` | 标题画面、暂停和设置 |
| `scripts/audio_director.gd` | 背景音乐与追加音效 |
| `scripts/game_feel.gd` | 视野、镜头平滑、抖动和速度线 |
| `scripts/touch_controls.gd` | 手机触屏摇杆（mobile 平台才启用） |
| `shaders/toon.gdshader` | 三阶卡通着色 |
| `shaders/toon_tex.gdshader` | 带图集贴图的卡通着色（低模建筑用） |
| `shaders/marble.gdshader` | 三平面映射的大理石材质 |
| `shaders/outline.gdshader` | 反向壳描边 |
| `tools/blender_make_*.py` | 车与地标的 Blender 生成脚本 |
| `tools/make_marble.py` | 程序化大理石贴图 |
| `tools/probe_city.gd` | headless 只建城，统计节点/三角数、打印坐标 |
| `tools/crop_png.py` | 裁掉截图多余边缘（不依赖 PIL） |

调试用参数（都在 `main.gd`，`--` 之后传）：`--bench` 帧率直方图、`--shot=路径` 截图、
`--hover` 悬停自检、`--gate` 开车穿过凯旋门、`--probe` 地形高度射线、`--models` 素材检视台。

## 反馈与建议

这是一个还在迭代中的个人项目，很希望听到你的意见。最有用的反馈是这几种：

- **手感**：开车 / 起飞 / 悬停哪里别扭，转向、速度、镜头跟不跟手
- **画面**：哪里空、哪里假、哪里卡（掉帧时按 `F3` 看帧率和帧时间）
- **玩法**：纯探索会不会无聊，想要什么目标（空中收集环、计时挑战、拍照打卡……）
- **Bug**：机型、系统版本、什么操作触发的，能带截图/录屏最好

提交方式：

- 有 GitHub 账号 → 直接开一个 [Issue](../../issues)，Bug 和建议都收
- 没有账号 → 发给把游戏传给你的人，我都能看到

**后续打算做（会变，欢迎插队）**：街道家具（长椅、垃圾桶、公交站）、更多地标、
iOS 版、以及按反馈调整手感和画质。空中计时赛已经有一版。

## 许可证

**本项目是 source-available，不允许商用。**

- **代码**：[PolyForm Noncommercial License 1.0.0](LICENSE) — 可阅读、可学习、可自行修改，
  但不得用于任何商业目的（售卖、付费下载、内购、捆绑销售、广告植入、营业场所展示等）。
- **文档与截图**：CC BY-NC-SA 4.0
- **第三方素材**：第三方的授权优先于本许可证，详见 [THIRD-PARTY.md](THIRD-PARTY.md)。
  例如 Kenney 的城市套件是 CC0 公共领域，**那部分素材本身允许商用**，不受本项目非商业限制。

想拿去商用？先联系我。个人玩、改着学、发给朋友，都随意。

## 致谢

- [Kenney](https://www.kenney.nl/) — City Kit (Commercial / Suburban)，CC0
- [Godot Engine](https://godotengine.org/) — MIT
- 字体使用系统自带（苹方 / 微软雅黑等），未打包分发任何字体文件

---

### English

A small arcade-style 3D exploration game: drive a rounded jet car, take off, hover and fly
through a procedurally generated low-poly city. Built with Godot 4.7. Personal hobby project.
**Source-available, non-commercial** (PolyForm Noncommercial 1.0.0); third-party assets keep
their own licenses (Kenney City Kit is CC0). Download the ready-to-run builds from Releases.

Feedback is very welcome — please open an [Issue](../../issues) (bugs, ideas, feel, visuals),
or tell whoever shared the game with you.

> Part of the code was written with AI assistance, then reviewed and adapted by the author.
