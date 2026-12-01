# TapTap 上架资料（章鱼棋）

上传包在 `build/taptap/OctopusChess-TapTap/`（打包产物，不进仓库），压缩包是 `build/taptap/OctopusChess-TapTap-upload.zip`。
目录结构和 pixelking 的 TapTap 包一致：

| 目录 | 内容 | 规格 |
|---|---|---|
| `1_package/` | 安装包 `OctopusChess-TapTap-<版本>-v<versionCode>-release.apk` | release 签名，arm64 + armeabi-v7a |
| `2_icon/` | `icon-512.png` 游戏图标 | 512×512 PNG |
| `3_banner/` | `banner-1920x1080.jpg` 横版宣传图，`cover-1800x1800.jpg` 方形封面 | JPG |
| `4_screenshots/` | 5 张游戏截图：首页、新手引导、连锁反应、胜利、8×12 大棋盘 | 1080×1920 PNG，竖屏 |
| `5_video/` | `gameplay-720x1280.mp4` 实机录屏，无旁白无字幕 | 30 秒，H.264 + AAC |

重新生成全部素材（需要窗口，不能 headless）：

```bash
cd godot
godot res://tools/store_capture.tscn -- art      # 图标、横幅、封面（同时更新安卓启动图标）
godot res://tools/store_capture.tscn -- shots    # 5 张截图
godot --write-movie /tmp/vid/m.png --fixed-fps 30 res://tools/store_capture.tscn -- video 30
swift tools/encode_video.swift ../build/taptap/frames /tmp/vid/m.wav 1.2333 ../build/taptap/5_video/gameplay-720x1280.mp4
./build_apk.sh
```

（音频偏移 = 录制的总帧数减 900，再除以 30。）

---

## 1. 基本信息

| 项目 | 填写 |
|---|---|
| 游戏名称 | 章鱼棋 |
| 英文名 | Octo Chain |
| 包名 | `com.johnz.octopuschess`（上架后不能再改） |
| 当前版本 | 见仓库根目录 `VERSION`（本次 0.5.1，versionCode 501） |
| 厂商 / 开发者 | CapJunkrat |
| 平台 | 安卓 |
| 屏幕方向 | 竖屏 |
| 是否联网 | 否，完全单机离线 |
| 收费方式 | 免费，无广告，无内购 |
| 语言 | 简体中文、英文（跟随系统，可在设置里切换） |
| 隐私政策网址 | https://capjunkrat.github.io/octopus_chess/privacy.html |
| 联系方式 / 反馈 | https://github.com/CapJunkrat/octopus_chess/issues |

**分类：** 策略（也可选休闲 / 棋牌）

**标签：** 策略、休闲、棋类、单机、离线、双人同屏、益智、可爱

---

## 2. 一句话简介

```
填满就爆炸，连锁吃光对手的萌系章鱼策略棋
```

（备选，更短：`格子满了就爆炸的连锁对战棋`）

## 3. 游戏简介

```
章鱼棋是一款竖屏单手就能玩的连锁反应策略棋。

规则只有一条：每个格子能装的章鱼数有上限——角落 2 只、边上 3 只、中间 4 只。放满就会"砰"地爆炸，章鱼飞向上下左右的邻格，把那里的对手章鱼全部变成你的颜色。被炸到的格子也满了？那就继续爆炸，一波接一波连锁下去，一步就能翻盘！

谁先把对手的章鱼清零，谁就赢。

游戏特色
• 一条规则、几秒上手：3×3 小棋盘新手引导，带你亲手打赢第一局
• 连锁越长越爽：爆炸、墨汁四溅、连锁计数，波次越多音调越高
• 人机对战：简单 / 中等 / 高级三档 AI，可选先手、后手或轮流
• 双人同屏：一台手机，和朋友轮流对战
• 三种棋盘：5×8、6×9、8×12，快节奏或深度对局随你选
• 随时继续：每一步自动存档，关掉游戏下次接着下
• 可爱的 Q 版章鱼、海底音乐和震动反馈，都可以在设置里调节
• 简体中文与英文

无广告，无内购，无需账号，可离线游玩。
```

## 4. 开发者的话

```
章鱼棋源自经典的"连锁反应"玩法：规则简单到一句话说完，但每一步都在算"会不会炸、炸完会不会被反炸"。我们给它加上了萌萌的章鱼、清晰的临界提示（快满的章鱼会紧张发抖）和三档 AI，希望你在等车、排队的几分钟里也能来一局，体验一步连锁翻盘的快乐。

遇到问题，可以在 设置 → 对局码 里复制当前对局码一起反馈，我们能一步步复现那局棋。
```

## 5. 更新说明（本版本）

```
0.5.1
• 全新美术：章鱼、棋盘、背景、特效和图标全部换成手绘风格
• 放子时冒水泡，吃子时闪光，连锁更有打击感
• 修复：设置页从文字区域开始拖动时无法滚动
```

---

## 6. 权限与隐私（请你逐项确认后再提交，这些是以你的名义做出的声明）

以下依据当前代码整理：

| 项目 | 情况 |
|---|---|
| 申请的权限 | 只有 `android.permission.VIBRATE`（震动反馈，可在设置里关闭）。不申请联网权限 |
| 收集个人信息 | 不收集。无账号、无广告、无统计、无崩溃上报、无第三方 SDK |
| 本地数据 | 设置、进行中的对局、新手引导进度，只存在应用私有存储里，卸载即删除 |
| 剪贴板 | 只有玩家点"复制"时写入对局码，点"粘贴并载入"时才读取 |
| 适龄 | 无暴力、无血腥、无社交、无付费，建议 8+ / 全年龄（以后台问卷为准） |

隐私政策页面源文件在仓库 `docs/privacy.md`（Markdown），由 GitHub Pages 发布为 privacy.html；TapTap 版的是 `docs/privacy-taptap.md`（privacy-taptap.html）。
