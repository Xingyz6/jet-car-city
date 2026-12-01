# 第三方材料与授权 / Third-party notices

本项目（喷气小汽车 / Jet Car City）自身代码采用 PolyForm Noncommercial 1.0.0。
下面列出的第三方部分**保留其原始授权**，第三方授权优先于本项目的非商业限制。

## 1. Kenney City Kit — CC0 1.0（公共领域）

- 来源：<https://www.kenney.nl/> — City Kit (Commercial) 2.1、City Kit (Suburban)
- 用途：城市建筑、住宅、店面、遮阳棚、遮阳伞、行道树、栅栏等低模
- 授权：Creative Commons Zero 1.0 Universal（CC0），可自由使用、修改、再分发，**包括商业用途**
- 原始授权文本见 `assets/kenney/commercial/LICENSE.txt`
- 依 Kenney 的建议在此致谢（CC0 不强制要求署名）

## 2. Godot Engine — MIT

- 来源：<https://godotengine.org/>
- 用途：游戏引擎；本项目导出的可执行文件内含 Godot 引擎代码
- 授权：MIT License，全文见 <https://godotengine.org/license>
- Copyright © 2014-present Godot Engine contributors；Copyright © 2007-2014 Juan Linietsky, Ariel Manzur

## 3. 字体

- 界面仍尽量使用操作系统自带字体（macOS：PingFang SC 等；Windows：Microsoft YaHei 等）
- 牌坊题字和店招打包了 [Droid Sans Fallback](https://android.googlesource.com/platform/frameworks/base/+/master/data/fonts/)（`assets/fonts/DroidSansFallback.ttf`），避免没有中文字体时把「华」画成「化」
- 授权：Apache License 2.0

## 4. 本项目自制内容

以下内容由本项目的脚本（Blender / Python）生成或手工编写，随本项目一起按 PolyForm
Noncommercial 1.0.0 授权：

- 车辆、巴黎圣母院、纽约世贸中心双塔、东方明珠等简化模型（`assets/*.glb`、`tools/blender_make_*.py`）
- 大理石贴图（`assets/tex/marble.png`，由 `tools/make_marble.py` 程序生成）
- 引擎 / 喷气 / 风噪 / 起降音效（`assets/audio/*.wav`，程序合成，无第三方音源）
- 背景音乐与追加音效（`assets/audio/polish/`，由 `tools/make_polish_audio.py` 程序合成，无第三方音源）。这一组音频单独以 CC0 贡献到公共领域，见该目录的 `LICENSE.md`
- 全部 GDScript 代码与着色器

### 关于现实地标

巴黎圣母院、世界贸易中心、东方明珠、协和广场式的城市布局等，均为**极简化的布景模型**，
只用于营造城市氛围；与真实建筑、其管理方或任何机构无关联，未获也未需其授权或背书。

## 5. 无第三方音源 / 无网络请求

游戏全程离线运行，不含任何网络请求代码，不收集、不上传任何数据。
计时赛的最佳成绩写在本机 Godot 用户目录（`user://time_trial.cfg`），不上传。
