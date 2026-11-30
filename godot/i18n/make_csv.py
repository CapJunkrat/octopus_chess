"""Generates i18n/strings.csv (Godot translation table). Edit the STRINGS table, then run:
    python3 i18n/make_csv.py
<b>..</b> marks emphasis; it becomes a red colour tag."""
import csv, os

RED = "#C63F37"
S = {
 "BRAND": ("Octo Chain", "章鱼棋"), "TAG": ("Critical Mass", "临界值"),
 "UNDO": ("Undo", "悔棋"), "RESTART": ("Restart", "重开"),
 "NAME_0": ("Coral", "珊瑚红"), "NAME_1": ("Navy", "深海蓝"),
 "YOU_SIDE": ("You · Coral", "你 · 珊瑚红"), "AI_SIDE": ("AI · {0}", "AI · {0}"),
 "TURN_YOU": ("Your move", "轮到你 落子"), "TURN_AI": ("AI's turn", "AI 回合"), "TURN_P": ("{0} to move", "{0} 落子"),
 "THINKING": ("AI thinking", "AI 思考中"), "CHAINING": ("{0} chain reaction…", "{0} 连锁中…"),
 "WINS": ("{0} wins!", "{0} 获胜！"), "WIN_YOU": ("You win!", "你赢了！"), "WIN_AI": ("AI wins", "AI 赢了"),
 "WIN_P": ("{0} wins!", "{0}章鱼 获胜！"), "STATS": ("{0} moves · longest chain {1} waves", "共 {0} 手 · 最长连锁 {1} 波"),
 "AGAIN": ("Play again", "再来一局"), "VIEW": ("See board", "看看棋盘"), "COMBO": ("Chain ×{0}", "连锁 ×{0}"),
 "DENY": ("That cell is your opponent's", "不能下在对手的格子上"), "NEW_ROUND": ("New game", "新的一局"),
 "TOAST_AI_FIRST": ("The AI goes first this game", "本局 AI 先手"),
 "SETTINGS": ("Settings", "设置"), "DIFFICULTY": ("AI level", "AI 难度"),
 "EASY": ("Easy", "简单"), "MEDIUM": ("Medium", "中等"), "HARD": ("Hard", "高级"), "LEVEL_TOAST": ("AI level: {0}", "AI 难度：{0}"),
 "LANGUAGE": ("Language", "语言"), "LANG_AUTO": ("System", "跟随系统"),
 "BOARD_SIZE": ("Board", "棋盘大小"),
 "NEXT_GAME_NOTE": ("Board size and first move apply from the next game.", "棋盘大小和先后手从下一局开始生效。"),
 "CLOSE": ("Close", "关闭"), "REPLAY_TUT": ("Replay tutorial", "重看新手引导"),
 "GROUP_GAME": ("Game", "对局"), "GROUP_SOUND": ("Sound & vibration", "声音与震动"),
 "TURN_ORDER": ("First move", "先后手"),
 "ORDER_PLAYER": ("Me", "我先手"), "ORDER_AI": ("AI", "AI 先手"), "ORDER_ALT": ("Alternate", "轮流"),
 "MUSIC": ("Music", "音乐"), "MUSIC_VOLUME": ("Music volume", "音乐音量"), "VIBRATION": ("Vibration", "震动"),
 "ON": ("On", "开"), "OFF": ("Off", "关"),
 "CHAIN_CAPPED": ("Chain stopped after {0} waves", "连锁太长，已在第 {0} 波停下"),
 # home screen
 "HOME_TAGLINE": ("Fill a cell until it bursts and win your opponent's octopi", "格子满了就爆炸，把对手的章鱼变成你的"),
 "HOME_CONTINUE": ("Continue", "继续游戏"), "HOME_CONTINUE_SUB": ("{0} · move {1}", "{0} · 第 {1} 手"),
 "HOME_AI": ("vs AI", "人机对战"), "HOME_AI_SUB": ("{0} · {1} board · first move: {2}", "{0} · {1} 棋盘 · {2}"),
 "HOME_PVP": ("2 players", "双人同屏"), "HOME_PVP_SUB": ("Take turns on one phone · {0} board", "一台手机轮流下 · {0} 棋盘"),
 "HOME_TUTORIAL": ("Tutorial", "新手教程"),
 "SFX_VOLUME": ("Sound effects", "音效音量"),
 "GAME_CODE": ("Game code", "对局码"),
 "GAME_CODE_NOTE": ("Attach it to a bug report: it replays this game move by move.", "提交问题时附上对局码，可以一步步完整复现这局棋。"),
 "COPY_CODE": ("Copy", "复制"), "PASTE_CODE": ("Paste & load", "粘贴并载入"),
 "NO_GAME_CODE": ("No game yet", "还没有对局"),
 "CODE_COPIED": ("Game code copied", "对局码已复制"),
 "CODE_LOADED": ("Game loaded at move {0}", "已载入对局（第 {0} 手）"),
 "CODE_LOADED_OTHER": ("Game loaded at move {0} (made with version {1})", "已载入对局（第 {0} 手，来自版本 {1}）"),
 "CODE_INVALID": ("No valid game code on the clipboard", "剪贴板里没有有效的对局码"),
 "VERSION_LABEL": ("Version {0}", "版本 {0}"),
 "CAP_2": ("Corner", "角落"), "CAP_3": ("Edge", "边缘"), "CAP_4": ("Middle", "中间"),
 "SIZE_TOAST": ("{0}×{1} · {2}", "{0}×{1} · {2}"),
 # tutorial
 "TUT_TURN": ("Tutorial", "新手引导"), "SKIP": ("Skip", "跳过"), "NEXT": ("Next", "下一步"),
 "TAP_HERE": ("Tap here", "点这里"), "TUT_DONE_TOAST": ("Tutorial done. Good luck!", "引导完成，祝你好运！"),
 "PRACTICE_GO": ("Play a practice game", "来一局练习赛"), "TUTOR": ("Coach", "陪练"), "TRY_HERE": ("Try here", "试试这里"),
 "HINT_WIN": ("<b>This move wins!</b> Tap the glowing cell.", "<b>这一步就能赢！</b>点亮着的格子。"),
 "HINT_CAPTURE": ("Burst the glowing cell to <b>capture the blue octopi</b> next to it!", "亮着的格子一炸，就能<b>吃掉旁边的蓝章鱼</b>，试试看！"),
 "HINT_CORNER": ("Grab a corner first: corners <b>burst at 2</b>, the fastest way to attack.", "先占个角落吧：角落 <b>2 只就爆炸</b>，最快发动攻击。"),
 "HINT_CHARGE": ("Make one of your cells <b>tremble</b>: one more and it bursts.", "让你的章鱼<b>发抖</b>：再放 1 只它就会爆炸。"),
 "HINT_BOOM": ("Boom! Watch the chain turn cells your colour.", "砰！看看连锁把谁变成了你的颜色。"),
 "HINT_WAIT": ("The coach AI is thinking…", "陪练 AI 正在想下一步……"),
 "PRACTICE_WIN": ("You won your first game!", "你赢下了第一局！"), "PRACTICE_LOSE": ("So close! Try again?", "差一点！再试一次？"),
 "START_REAL": ("Start a real game", "开始正式对战"), "PRACTICE_AGAIN": ("Practice again", "再练一局"),
 "TUT_CAP_TITLE": ("Every cell has a limit", "每个格子容量不同"),
 "TUT_CAP_PRE": ("The number is the cell's <b>burst point</b>: it bursts when it holds as many octopi as it has neighbours.",
                 "格子里的数字就是它的<b>爆炸点</b>：邻居有几个，放到几只就会爆炸。"),
 "TUT_CORNER_TITLE": ("Corner: bursts at 2", "角落：2 只就爆炸"),
 "TUT_CORNER_PRE": ("This corner already holds 1 octopus and is trembling. Tap it to add one more!", "这个角落已有 1 只章鱼，正在发抖。点它再放 1 只！"),
 "TUT_CORNER_POST": ("Pop! A corner has <b>2 neighbours</b>, so it splits into <b>2 octopi</b>: one right, one down.",
                     "砰！角落只有 <b>2 个邻居</b>，所以分裂成 <b>2 只</b>，飞到右边和下面。"),
 "TUT_EDGE_TITLE": ("Edge: bursts at 3", "边上：3 只就爆炸"),
 "TUT_EDGE_PRE": ("An edge cell has 3 neighbours and already holds 2. Add one more.", "边上的格子有 3 个邻居，已经放了 2 只。再放 1 只试试。"),
 "TUT_EDGE_POST": ("It splits into <b>3</b>: left, right and down.", "分裂成 <b>3 只</b>：左、右、下各 1 只。"),
 "TUT_CENTER_TITLE": ("Middle: bursts at 4", "中间：4 只就爆炸"),
 "TUT_CENTER_PRE": ("A middle cell has 4 neighbours and holds up to 3. Tap it!", "中间格有 4 个邻居，最多存 3 只。点它！"),
 "TUT_CENTER_POST": ("It splits into <b>4</b>: up, down, left and right.", "分裂成 <b>4 只</b>：上下左右各 1 只。"),
 "TUT_CAPTURE_TITLE": ("Capture", "吃掉对手"),
 "TUT_CAPTURE_PRE": ("Octopi flying out of a burst <b>turn every blue octopus</b> in the cells they land on to your colour. Tap this edge cell!",
                     "爆炸飞出去的章鱼，会把邻格里的蓝章鱼<b>全部变成你的颜色</b>。点这个边格！"),
 "TUT_CAPTURE_POST": ("The blue octopi are yours now! The top-left corner filled up too, so it <b>burst again</b>. That's a chain reaction.",
                      "蓝章鱼全被同化！左上角随后也满了，于是<b>继续爆炸</b>，这就是连锁反应。"),
 "TUT_DONE_TITLE": ("Remember three numbers", "记住这三个数字"),
 "TUT_DONE_PRE": ("A trembling octopus bursts with one more. Once both sides have moved, wipe out every enemy octopus to win. Now try a game against the coach AI!",
                  "颤抖的章鱼 = 再放 1 只就爆炸。双方各下一手后，把对手章鱼清零就赢了。来和陪练 AI 下一局吧！"),
 "TUT_PRACTICE_TITLE": ("Practice: win your first game!", "练习赛：赢下第一局！"),
 # TapTap build only (game/store_gate.gd, ui/gate_screen.gd)
 "GATE_CONSENT_BODY": ("Before you play, please read and agree to our Privacy Policy. This version uses TapTap login and TapTap's real-name verification and play-time limits (TapSDK by 易玩（上海）网络科技有限公司).",
                       "开始游戏前，请阅读并同意《隐私政策》。本版本使用 TapTap 登录和 TapTap 实名认证与防沉迷服务（TapSDK，由易玩（上海）网络科技有限公司提供）。"),
 "GATE_AGREE": ("Agree and continue", "同意并继续"), "GATE_DECLINE": ("Disagree and quit", "不同意并退出"),
 "GATE_PRIVACY": ("Privacy Policy", "查看隐私政策"),
 "GATE_LOGIN": ("Log in with TapTap", "TapTap 登录"),
 "GATE_LOGIN_HINT": ("Log in with TapTap to complete real-name verification, as required for minors' play-time protection.", "按照未成年人防沉迷要求，请先用 TapTap 登录并完成实名认证。"),
 "GATE_LOGIN_FAILED": ("TapTap login failed. Please try again.", "TapTap 登录失败，请重试。"),
 "GATE_LOGGING_IN": ("Logging in…", "正在登录…"), "GATE_VERIFYING": ("Checking real-name verification…", "正在进行实名认证…"),
 "GATE_RETRY": ("Try again", "重试"),
 "GATE_PERIOD": ("Under the rules for minors, games are only open at certain times. Please come back then.", "根据未成年人防沉迷规定，当前时段无法游戏，请在允许的时段再来。"),
 "GATE_DURATION": ("You have used up today's play time under the rules for minors.", "根据未成年人防沉迷规定，今日游戏时长已用完。"),
 "GATE_AGE": ("This game isn't available for your age.", "你的年龄不满足本游戏的适龄要求。"),
 "GATE_REALNAME_STOP": ("Real-name verification is needed before you can play.", "需要完成实名认证后才能开始游戏。"),
 "GATE_ERR_NETWORK": ("Can't reach TapTap's verification service. Check your network and try again.", "无法连接 TapTap 认证服务，请检查网络后重试。"),
 "GATE_ERR_TIMEOUT": ("Real-name verification isn't responding. Check your network and try again.", "实名认证没有响应，请检查网络后重试。"),
 "GATE_ERR_CONFIG": ("This build is missing its TapTap configuration (Client ID).", "此安装包缺少 TapTap 配置（Client ID），无法认证。"),
 "GATE_ERR_PLUGIN": ("The TapTap component is missing from this build.", "此安装包缺少 TapTap 组件，无法认证。"),
}

def color(text, col):
    return text.replace("<b>", f"[color={col}]").replace("</b>", "[/color]")

out = os.path.join(os.path.dirname(__file__), "strings.csv")
with open(out, "w", newline="", encoding="utf-8") as f:
    w = csv.writer(f, lineterminator="\n")
    w.writerow(["keys", "en", "zh"])
    for k, (en, zh) in S.items():
        col = RED
        w.writerow([k, color(en, col), color(zh, col)])
print(f"wrote {len(S)} keys to {out}")
