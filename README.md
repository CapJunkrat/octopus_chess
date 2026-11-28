# 章鱼棋 Octopus Chain Reaction（临界值版）

竖屏手机休闲策略对战。当前阶段：**可点击 Web Demo**（用来验证规则和手感），正式版将用 **Godot 4** 开发。

## 试玩 Demo

- 直接用浏览器打开 `web_demo/index.html`（手机上可用 Chrome/Safari 的设备模拟，或用下面的 Artifact 链接）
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

| 文件 | 作用 |
|---|---|
| `scripts/game_rules.gd` | 纯规则 + AI（`GameRules`），从 Web 版 engine 一比一移植，AI 在工作线程里算 |
| `scripts/board.gd` | 画棋盘、章鱼、抖动/弹跳/翻面、飞行章鱼、墨汁水滴、连锁横幅、震屏；点击 → 格子序号 |
| `scripts/main.gd` | 回合流程（按波次 `await` 0.2s）、胜负判定、悔棋、HUD、设置/胜利弹窗、Android 返回键 |
| `scripts/octo_art.gd` | 调色板 + 矢量 Q 版章鱼（普通脸 / 紧张脸），启动时烘焙成贴图 |
| `scripts/sfx.gd` | 合成音效（落子水泡、逐波升调的"啵"、同化、胜利琶音） |
| `scripts/widgets.gd` | 比分条、图标、海水背景等小控件 |
| `tests/test_rules.gd` | 无头规则测试：`godot --headless --script res://tests/test_rules.gd` |

- AI 难度：`GameRules.ai_choose(..., level)`，`easy / medium / hard`，以及新手练习赛专用的 `tutor`（故意让玩家赢）
- 多语言：文案在 `i18n/make_csv.py` 里改，运行 `python3 i18n/make_csv.py` 生成 `i18n/strings.csv`（Godot 自动导入成翻译）；启动时按系统语言选中/英，设置里可切换
- 新手引导：`main.gd` 的 `TUT` 表，3×3 棋盘 6 步讲解 + 1 局对 `tutor` AI 的练习赛；完成后写入 `user://settings.cfg` 的 `tut_done`
- 换成正式美术：在 `main.gd` 的 `_bake_textures()` 里把 `board.textures[阵营][0 普通/1 紧张]` 换成 PNG 贴图即可
- 开发用：`godot -- --autoplay` 让 AI 自己打自己，方便看动画

### 打包 APK

```bash
cd godot && ./build_apk.sh          # 跑测试 + 导出签名 release APK → build/octopus_chess.apk
./build_apk.sh debug                # 调试包
adb install -r ../build/octopus_chess.apk
```

- 包名 `com.octochain.octopuschess`，版本号在 `export_presets.cfg` 的 `version/code`、`version/name`
- Release 签名用 `~/Library/Application Support/Godot/keystores/octopus_chess-release.keystore`，密码在同目录 `octopus_chess-release-credentials.txt`，通过环境变量传给 Godot，不进工程文件。**这个 keystore 要备份**：上架后丢了就无法再更新同一个应用

## 美术

见 `ART_PROMPTS.md`，可交给图像模型生成 Godot 版所需的素材。
