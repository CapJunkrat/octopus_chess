# 章鱼棋 Octopus Chain Reaction（临界值版）

竖屏手机休闲策略对战。当前阶段：**可点击 Web Demo**（用来验证规则和手感），正式版将用 **Godot 4** 开发。

## 试玩 Demo

- 直接用浏览器打开 `web_demo/index.html`（手机上可用 Chrome/Safari 的设备模拟，或用下面的 Artifact 链接）
- 引导原型：`web_demo/tutorial_v2.html`（新版新手引导，只点棋盘）、`web_demo/puzzles.html`（解谜：进阶 8 关 + 大师 6 关）。
  两页共用 `web_demo/kit/octo_kit.{js,css}`（规则引擎、棋盘视图、手指/箭头标记、音效）
- `web_demo/game.html` 是同一份内容去掉了 `<html>/<head>` 外壳，用于发布成 claude.ai Artifact
  - 修改后重新生成 index：在项目根目录运行
    `{ printf '<!doctype html>\n<html lang="zh-CN">\n<head>\n<meta charset="utf-8">\n<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover, user-scalable=no">\n</head>\n<body>\n'; cat web_demo/game.html; printf '\n</body>\n</html>\n'; } > web_demo/index.html`

## Demo 结构（方便之后移植到 Godot）

`game.html` 里有两段 `<script>`：

| 段落 | 内容 | Godot 对应 |
|---|---|---|
| `<script id="engine">` | 纯逻辑，无 DOM：`makeBoard` 临界值/邻接表、`waveStep` 单波爆炸、`applyHits` 同化、`simMove` 无动画整步、`aiChoose` 启发式 AI | `GameRules.gd`（`RefCounted`，纯数据，可无头测试） |
| 第二段 `<script>` | 渲染、波次动画、音效、HUD、悔棋、设置 | `Board.tscn` + `Cell.tscn` + `HUD.tscn`，波次用 `await get_tree().create_timer(0.2).timeout` |

### 关键规则实现要点

- 棋盘用一维数组 `owner[]`（-1 / 0 / 1）+ `count[]`，`CRIT[i]` = 邻居数（角 2 / 边 3 / 中 4）
- 每波：先找出本波所有 `count >= CRIT` 的格子 → 统一 `count -= CRIT`（为 0 则 owner 置空）→ 再统一把分裂出的章鱼加到邻居并同化
- 只扫描上一波被影响的格子（frontier），不用每波全盘扫描
- `总手数 >= 2` 后，**每波结算完立刻**检查对手是否清零，清零即中止剩余连锁并判胜
- 不变量（已用无头测试验证）：场上章鱼总数 = 已落子手数；每步结束后不存在 `count >= CRIT` 的格子

### AI（深海蓝）

对每个合法落点做一次完整模拟，打分：
1. 连锁吃掉的敌方章鱼数 ×12（+ 连锁波数）
2. 空的角落 +6、边缘 +3
3. 落点紧邻敌方"差 1 爆炸"的格子 → 扣分（越堆越扣）
4. 把己方格子推到"差 1 爆炸"状态 +4
5. 再看一步：对手最好的反击能吃掉我多少只 ×9 扣分；能被对手直接清盘则大幅扣分

8×12 棋盘上单步计算 < 10ms，延迟 400ms 落子模拟思考。

## Godot 工程（`godot/`，Godot 4.7.2，GL Compatibility）

```
godot/
  scenes/main.tscn            组合根：Hud + Board + CoachCard + 各弹窗（在编辑器里改布局）
  scenes/ui/*.tscn            home_screen / hud / coach_card / win_dialog / settings_panel / toast
  ui/theme.tres               主题：按钮、分段按钮、卡片等样式（类型变体 Primary / Seg / Card ...）
  ui/fonts/*.tres             中文 / 英文 / 数字字体（FontVariation）
  scripts/
    core/game_rules.gd        纯规则 + AI；play_move() 一次算完整步并记录每一波
    core/game_session.gd      一局的状态：轮次、先手方、悔棋历史、胜负；to_dict/from_dict 存档
    core/save_game.gd         进行中的对局存到 user://savegame.json（每步之后），首页"继续游戏"读取
                              存档 = 开局局面 + 落子序列（载入时重放），8×12 整局约 1 KB
    core/game_code.gd         对局码 OCTO1:<版本>:<数据>：开局 + 全部落子 + 校验，设置里复制/粘贴载入
    core/game_types.gd        枚举：模式、AI 难度、先后手
    core/unlocks.gd           难度阶梯：棋盘 5×5 → 6×9 → 8×12、高级 AI 需先赢中等（纯规则）
    core/tutor_hints.gd       练习赛里手指指向的建议落点（纯规则）
    core/puzzle_data.gd       解谜关卡数据：进阶 8 关 + 大师 6 关（原型与求解验证见 web_demo/puzzles.html）
    core/puzzle_judge.gd      解谜判定：蓝方最优应对、哪一步还能赢、提示落点、成功/失败（纯规则）
    game/app_flow.gd          界面流程：首页、新局/继续/教程、结束弹窗、存档、对局码
    game/match_controller.gd  走子、按波回放动画、AI 线程（退出时等线程结束）；取消只停动画
    game/tutorial.gd          新手引导：只点棋盘，5 课（角/边/中/吃子/清零获胜）自动推进 + 陪练练习赛
                              原型见 web_demo/tutorial_v2.html
    game/unlock_gate.gd       记录赢过的棋盘大小/难度；跳级选择（含未通关进阶就进大师）时弹"高手，懂？"提醒
    game/puzzle_mode.gd       解谜挑战：只点棋盘，答错自动复位，提示/手指，多步关卡可"重来"
    autoload/settings.gd      Settings 自动加载：偏好、存档、语言，变化时发 changed 信号
    board/board.gd            棋盘布局、点击 → 格子序号、特效 API；每格由 board/cell_painter.gd 绘制
    board/art.gd              美术注册表：取贴图 / 序列帧 / 各姿态章鱼，缺图时退回矢量
    board/board_fx.gd         特效：飞行章鱼、墨汁、放子水泡、吃子闪光、连锁横幅、震屏
    board/board_marks.gd      新手引导标记：目标光圈、点按的手指、飞向邻格的箭头 + 幽灵章鱼、容量槽（圆点 + 爆炸星）
    board/trophy_art.gd       矢量奖杯（引导里清零获胜时出现）
    board/octo_art.gd         调色板 + 矢量章鱼（美术缺失时的后备）
    audio/sfx.gd              合成音效（SFX 总线）
    audio/music.gd            背景音乐（Music 总线，循环），音乐开关和音量在设置里
    audio/haptics.gd          震动（爆炸、吃子、点错、获胜），设置里可关
    audio/audio_mixer.gd      把设置应用到音频总线（总静音、音乐/音效音量）和震动
    platform/frame_pacer.gd   空闲 30 帧 / 动画 60 帧；platform/safe_area.gd 刘海屏边距
    board/octo_baker.gd       把矢量章鱼烘焙成贴图（OctoArt.baked），换正式美术只改这里
    ui/*.gd                   各界面的视图脚本（只发信号/收数据）和小控件
    main.gd                   组合根：只负责把视图和控制器连起来（约 120 行，不要往里堆功能）
  tests/run_tests.sh          跑无头测试：不带参数 = 快速集（约 6 秒，打包脚本会先跑，失败就不打包）；
                              changed = 只跑和未提交改动相关的测试；all = 全部（约 20 秒，提交到 main / 发版前跑）；
                              也可以点名，如 tests/run_tests.sh rules flow。tests/run_all.sh = all
    test_rules.gd             规则、play_move 与 sim_move 一致、悔棋、存档、对局码、随机对局的不变量（快）
    test_ai.gd                AI 难度阶梯、AI 胜随机、每步耗时、陪练 AI 会输（慢，约 8 秒；改 game_rules.gd 时跑）
    test_i18n.gd              代码/场景/运行时拼出的翻译键都在 strings.csv 里，中英都有、占位符一致
    test_art.gd               处理后的美术图存在、透明度和帧数正确
    flow_harness.gd           端到端测试的公共部分（启动主场景、等待、按按钮）
    test_flow.tscn            在真实主场景上走完引导、练习赛、人机/双人、设置、语言、对局码、返回键
    test_puzzles.tscn         每关唯一解、提示路线能赢；解谜界面：答错复位、提示、重来、进大师提醒、进度保存
    test_ladder.tscn          难度阶梯：旧 5×8 设置迁移、哪些胜利会记录、跳级选择时的提醒弹窗；练习赛提示
    test_chains.tscn          长连锁打完并获胜、200 波上限、越连越快（慢，约 5 秒；改连锁/回放时跑）
    test_gate.tscn            TapTap 版的隐私同意、登录、实名认证结果码、超时、调试日志面板
  tests/ui_preview.tscn       走一遍引导 + 设置，用 --write-movie 录帧肉眼检查界面
  tests/perf_probe.tscn       （需窗口）测空闲/设置页/连锁时的帧率和每帧绘制调用数
  tools/make_icons.gd         SVG 图标 → 安卓启动图标 PNG
  tools/process_art.gd        art_source/ 原图 → assets/art/ 游戏用图
  tools/store_capture.tscn    商店素材：图标/横幅/封面（-- art）、截图（-- shots）、录屏帧（-- video）
  tools/encode_video.swift    录屏帧 + 音频 → mp4（macOS AVFoundation，无需 ffmpeg）
  tools/make_music.py         生成背景音乐 assets/audio/ocean_lullaby.wav（C 大调、84 BPM、16 小节无缝循环）
```

- 数据流：点击 → `MatchController.try_play()` → `GameSession.play()` 立即提交整步，返回 `MoveResult`（每一波的爆炸格、落点、被吃的格子、中间棋盘）→ 控制器按 0.2 秒一波回放给 Board。以后做"跳过动画"只需直接显示最终棋盘
- AI 难度：`GameRules.ai_choose(..., level)`，`easy / medium / hard`，以及新手练习赛专用的 `tutor`（故意让玩家赢）
- 多语言：文案在 `i18n/make_csv.py` 里改，运行 `python3 i18n/make_csv.py` 生成 `i18n/strings.csv`。场景里的静态文字直接写翻译键（如 `UNDO`），Godot 自动翻译；动态文字在代码里 `tr()`
- 新手引导：`tutorial.gd` 的 `STEPS` 表；完成后写入 `Settings.tut_done`
- 美术：生成的原图放在仓库根目录 `art_source/`（不进游戏包），运行 `godot --headless --script res://tools/process_art.gd` 去掉白底/假棋盘格、切序列帧、裁剪缩放，输出到 `godot/assets/art/`。代码只通过 `board/art.gd`（`Art`）取图，缺哪张就自动退回矢量画法；`tests/test_art.gd` 检查每张图都在、背景真的透明、序列帧数正确
- 版本号：只改仓库根目录的 `VERSION`（如 0.4.0）。`build_apk.sh` 会运行 `tools/version.py sync` 同步到 project.godot 和导出设置（Android versionCode = 主×10000 + 次×100 + 修订）；测试会检查三处一致
- 复现问题：设置 → 对局码 → 复制，贴到问题报告里；开发时用 `godot -- --game-code=OCTO1:...` 或设置里"粘贴并载入"直接回到那一步
- 流程：首次启动 → 新手引导 → 练习赛赢了直接进人机对战；之后启动 → 首页（继续游戏 / 人机对战 / 双人同屏 / 教程 / 设置）。对局中返回键或首页按钮回首页，首页按返回键退出
- 长连锁自动加速：前 4 波每波 0.2 秒，之后每波缩短到上一波的 86%，最快 0.04 秒（68 波从 13.6 秒降到 3.9 秒）；一次连锁最多 200 波，到了就停下并提示
- 耗电：空闲时（只有章鱼在轻轻晃）限 30 帧，走子/AI 思考/特效期间 60 帧（`main.gd` 的 IDLE_FPS / ACTIVE_FPS）；弹窗盖住时棋盘和背景不重绘；HUD 图标和棋盘都用烘焙好的章鱼贴图
- 开发用：`godot -- --autoplay` 让 AI 自己打自己（只在 debug 构建生效）

### 打包 APK

两个版本，用同一套代码：

| 版本 | 命令 | 输出 | 包名 | 说明 |
|---|---|---|---|---|
| 离线版 | `./build_apk.sh` | `build/octopus_chess.apk` | `com.johnz.octopuschess` | 不联网，没有任何 TapTap 代码 |
| TapTap 版 | `./build_apk.sh taptap` | `build/octopus_chess-taptap.apk` | `com.johnz.octochain` | 加了 TapTap 登录 + 实名认证/防沉迷 |

`build/` 只放当前这一套两个 APK。打包时如果 `build/` 里已有别的版本的 APK，`build_apk.sh` 会先把它移到 `releases/`（不进 git），文件名形如 `octopus_chess-offline-0.5.0-v500.apk`、`octopus_chess-taptap-0.6.0-v600.apk`。

```bash
cd godot && ./build_apk.sh          # 跑测试 + 离线版 release APK
./build_apk.sh taptap               # TapTap 版（Gradle 构建，第一次会下载依赖）
./build_apk.sh all                  # 两个都打
./build_apk.sh taptap debug         # 调试包
adb install -r ../build/octopus_chess.apk
```

- 版本号在仓库根目录 `VERSION`（两个版本共用）
- Release 签名用 `~/Library/Application Support/Godot/keystores/octopus_chess-release.keystore`，密码在同目录 `octopus_chess-release-credentials.txt`，通过环境变量传给 Godot，不进工程文件。**这个 keystore 要备份**：上架后丢了就无法再更新同一个应用
- TapTap 版调试：登录页上连续点章鱼图标 5 次，弹出诊断日志（本游戏 + TapSDK 的 logcat，Client ID/Token 和令牌已遮盖），点「复制」后贴出来即可，不用连电脑。实名认证 20 秒没有结果会提示重试
- 两个版本都只打 64 位（arm64-v8a）：去掉 32 位后包小了约 25 MB（离线版约 36 MB，TapTap 版约 39 MB），代价是只支持 32 位的老手机装不上
- 打完包脚本会检查：离线版不能申请联网权限、不能有 TapTap 内容；TapTap 版必须带上插件；两个版本都不能带 arm64-v8a 以外的 .so

#### TapTap 版是怎么接上的

- `android_plugin/`：我们自己写的 Godot Android 插件（Java），只调用 TapTap 官方 TapSDK 4.11.1（Maven Central 的 `com.taptap.sdk:tap-core / tap-login / tap-compliance`），不做判断
- `godot/addons/taptap_gate/`：导出插件。导出预设里勾了 `taptap_gate/enabled` 才会加入插件 AAR、TapSDK 依赖、`taptap` 功能标签和 Client ID；离线版预设不勾，什么都不加
- `scripts/game/store_gate.gd`：流程和判断（同意隐私政策 → 初始化 TapSDK → TapTap 登录 → 实名认证/防沉迷 → 放行或拦下）。只有 TapTap 版（`taptap` 功能标签）有这道门，其他构建、桌面和测试直接放行
- `scripts/ui/gate_screen.gd`：门的界面，只显示状态、上报点击
- TapTap 的 Client ID / Client Token 优先读环境变量 `TAPTAP_OCTOCHAIN_CLIENT_ID`、`TAPTAP_OCTOCHAIN_CLIENT_TOKEN`（例如写在 `~/.zshrc` 里 export），来自开发者中心 → 游戏服务 → 应用配置（TapTap 条目 1116762）。没设环境变量时，才读仓库根目录的 `octopus_chess-taptap.txt`（已加入 .gitignore；也可放在 `~/Library/Application Support/Godot/keystores/`）：`client_id=…`、`client_token=…`。`TAPTAP_OCTOCHAIN_SERVER_SECRET`（或文件里的 `server_secret`）只给服务器用：打包脚本在启动 Godot 和 Gradle 之前就把它清掉，只用来检查 APK 里绝不包含它。打包一开始（跑测试之前）就会检查这几个 key：Client ID 18 位、Client Token 40 位、Server Secret 32 位，都只能是字母和数字。缺了或格式不对就直接停止打包（退出码 3），只报告是哪个 key、来源和长度，不打印 key 本身
- 测试：`tests/test_gate.tscn` 用一个假的 TapTap 后端走完所有结果码；真正的登录和实名只能在手机上验证

## 上架

- TapTap：填写资料和上传包说明见 `docs/taptap/LISTING.md`；上传包生成在 `build/taptap/`
- 隐私政策：离线版 `docs/privacy.md`（https://capjunkrat.github.io/octopus_chess/privacy.html），TapTap 版 `docs/privacy-taptap.md`（https://capjunkrat.github.io/octopus_chess/privacy-taptap.html），由 GitHub Pages 发布

## 美术

见 `ART_PROMPTS.md`，可交给图像模型生成 Godot 版所需的素材。
