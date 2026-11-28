# 章鱼棋 美术素材提示词

> 0.4.0 起已接入第一批美术：原图在 `art_source/`，处理脚本 `godot/tools/process_art.gd`，游戏用图在 `godot/assets/art/`。
> 替换某张图：用同样的文件名放进 `art_source/`，重跑处理脚本即可（白底或"假透明棋盘格"背景都会被自动去掉）。

给图像模型使用。提示词用英文（大多数模型对英文更稳定），中文是说明。
所有角色素材统一要求：**透明背景 PNG、正方形画布、主体居中、四周留 8% 边距、同一套画风**。
建议先出 1 张"风格定调图"，满意后在之后每条提示词里附上这张图做风格参考。

---

## 0. 风格定调（Style Key）

```
Cute chibi octopus mascot for a casual mobile puzzle game, kawaii style, round dome head,
huge glossy eyes with two white highlights, small pink blush cheeks, tiny smile,
four short stubby curled tentacles, thick soft dark outline, flat cel shading with one soft
highlight on the head, clean vector look, sticker style, transparent background, centered,
no text, no shadow on ground
```

两个阵营在此基础上换色：
- 珊瑚红：`coral red body #FF6B5E, darker outline #C63F37`
- 深海蓝：`deep sea blue body #3E7BEA, darker outline #2147A6`

---

## 1. 章鱼角色（每个阵营各一套，512×512）

| 文件名 | 用途 | 提示词追加 |
|---|---|---|
| `octo_{red,blue}_idle.png` | 格子里静止 | `standing still, relaxed happy expression, tentacles gently curled` |
| `octo_{red,blue}_charged.png` | 差 1 只就爆炸（会配合颤抖动画） | `nervous tense expression, wide eyes, small sweat drop, body slightly puffed up, cheeks bright red, about to burst` |
| `octo_{red,blue}_fly.png` | 爆炸时飞向邻格 | `jumping through the air, tentacles spread out behind, excited open-mouth expression, slight motion pose` |
| `octo_{red,blue}_win.png` | 胜利弹窗 | `celebrating, tentacles raised up, eyes closed happily in ^ ^ shape, tiny sparkles around` |
| `octo_{red,blue}_sad.png` | 失败方（可选） | `sad expression, teary eyes, drooping tentacles` |

> Godot 中 2 只/3 只的组合（并排、品字形）用同一张 idle 图缩放摆放，不需要单独出图。

---

## 2. 棋盘与格子（256×256，可九宫格拉伸）

```
Single square tile for a mobile board game, rounded corners, pale aqua sea-glass color #E2F3F1,
subtle top-left light gradient, soft inner shadow at the bottom edge, smooth clean vector,
top-down view, transparent background outside the tile, no text
```

追加变体：
- `tile_red.png`：`tinted soft coral pink #FFE1DB`
- `tile_blue.png`：`tinted soft periwinkle blue #DAE6FF`
- `board_frame.png`：`rounded rectangle board frame, deep teal #1E5A63, chunky toy-like edge with a darker bottom lip #143F46, empty center, 9-slice friendly, transparent background`

---

## 3. 特效（序列帧，横向 sprite sheet）

**墨汁爆开** `fx_ink_{red,blue}.png`，8 帧，每帧 256×256：
```
Sprite sheet, 8 frames in a single row, cartoon ink splash bursting outward from the center,
frame 1 a small dense blob, frames 2-5 expanding splat with droplets flying out,
frames 6-8 fading and thinning out, coral red ink (or deep blue ink), flat vector style,
transparent background, evenly spaced frames, no text
```

**水泡** `fx_bubbles.png`，6 帧：
```
Sprite sheet, 6 frames in a row, small cluster of cute cartoon water bubbles rising and popping,
white with light cyan rim and a tiny highlight, transparent background
```

**同化闪光** `fx_convert_star.png`：
```
Small 4-point sparkle star burst, white core with soft colored glow, cartoon style, transparent background
```

---

## 4. 背景（1080×1920 竖屏）

```
Vertical mobile game background, shallow tropical lagoon seen from above, soft gradient from
light aqua #C9EEEA at top to teal #86CBD2 at bottom, gentle caustic light ripples, a few scattered
cute bubbles, tiny seaweed and pebbles only near the bottom edge, very low detail in the center
area so a game board can sit on top, flat illustration style, no characters, no text
```

---

## 5. UI 图标（128×128，单色描边风）

```
Mobile game UI icon, rounded thick stroke line icon, deep teal #143F46 stroke on transparent
background, friendly rounded ends, no fill, simple: [ICON]
```
`[ICON]` 依次替换为：`undo arrow`、`circular restart arrow`、`speaker on`、`speaker muted with x`、`settings sliders`、`two players side by side`、`robot head`。

---

## 6. 标题 Logo（1024×512）

```
Game logo text "章鱼棋" in a chunky rounded playful Chinese display font, deep teal #143F46 with
white inner stroke and thick dark outline, a small coral red octopus peeking over the first character
and a small blue octopus hanging from the last character, sticker style, transparent background
```
（中文字形图像模型常出错，可只生成装饰章鱼，文字在 Godot 里用字体排版。）

---

## 音效（如果要换掉合成音）

Demo 里是 Web Audio 实时合成，Godot 版可以先用 `AudioStreamGenerator` 复刻，或找/生成以下短音效：
- `plop.wav`：清脆水泡"啵"，80ms
- `pop_01..12.wav`：短促"啵"，逐个升高两个半音（连锁第 N 波播放第 N 个）
- `convert.wav`：轻快"叮"
- `win.wav`：五音上行琶音
