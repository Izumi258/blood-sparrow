# 《血雀》AI 接手说明

2026-12-18 · Windows 中文单机 · Godot 4.5.1 stable 标准版 · GDScript

目前到 **M4 第一人称三维内部试玩**。已有从选牌、对战、跨局结算到整场胜负和重赛的流程，可直接试玩。最近的游戏提交是 9149573，以下状态以该版本为准。接手时先看最新 Git 记录，后续提交可能已改变现场。

## 先从哪里开始

1. 主工作区 E:\AIgame。先读 AGENTS.md 和 ANGENTS.md，再看本文件、README.md 和 docs/项目规划.txt。规划包含多轮历史方案，旧的血罐、手部动画和立直操作已被后续决定取代。
2. 用户第一次做游戏，中文沟通，常规技术和设计由开发 AI 决定。每次修改前看 git status --short --branch、git log -5 --oneline 和相关差异，跑基线。修改后复验，按路径或分块暂存，审阅 git diff --cached 并运行 git diff --cached --check，按独立目标本地提交，报告短哈希、验证和遗漏。阶段变化同步项目规划。未经授权不推送、不改写历史。
3. 看已打包版本可运行 .work\SiHe-LocalVoice-9149573f\SiHe.exe。桌面和抽血特写见 .work\room-desk.png、.work\room-meter.png，固定牌例表演见 .work\room.avi。以上是本机产物，克隆仓库不会自动带过去。E:\AIgame-stable 是单独的稳定工作树，交接时已同步到 9149573。
4. 看开发现场可双击 3D牌桌试玩.cmd，或在 Godot 打开 project.godot 按 F5 进入菜单。直接看牌桌可打开 demo/table.tscn 按 F6。退出后不续存整场对局，设置和试玩统计另行保存。

## 必须延续的体验

- 地下麻将馆，第一人称，玩家单挑 AI。每小局双方各拿 17 张，主动封存 4 张，留下 13 张。封存牌只对本人可见，不回墙、不算弃牌、不触发振听。之后东家先摸。
- 当前双人适配共 108 张，万子只留一万和九万。常规墙 36 张，王牌 14 张，另有 24 张不参与。支持吃碰杠、抢杠、立直、振听、自摸、荣和、流局和连庄。详细规则与符番计分表见 README.md 和规则代码。
- 每人初始 2000cc 生命。和牌按符数、番数算点，每 1000 点抽 100cc；倍满以上最多抽到剩 100cc。立直宣告通过后扣 100cc，和牌者收池，生命最多回到 2000cc。未分配的注、剩余生命和未用道具跨局延续。每局补两件道具，上限六件，有老花镜、铜镜、收音机、磁铁、护身符（抵消 300cc）、绷带（回复 200cc）。
- 立直时先点下方中央的点棒进入准备，再点黄光候选牌才出棒。Esc 优先取消准备。保留这个顺序。
- 用户已取消 3D 手部。保留实体牌移动、起牌、摸打、吃碰杠、点棒、推倒和牌、双墩翻里指示牌、抽血特写、濒死和最终胜负。推倒时手牌绕底棱翻落并轻弹，整排平放后单独提起和牌张，空中转横再落桌，随后镜头才转向里指示牌。立直和牌每批两墩，余单独翻。整墩落到手牌旁的下框内，整墩先落到手牌右侧，表牌提起移到手牌侧放稳，再掀起里牌下端向桌心翻 180°，沿短弧落回下框旁。牌面保持像素化，与牌身亮度协调，避免额外发光和恢复旧磨损。
- 三维副露从各座右手桌角向桌心排。六件道具分两组三格直接放在近侧牌山两旁的桌毡细线框内，无底板。
- 三维桌右侧是旧式计数器，面板朝左。用户多次要求缩小，现机身和双泵为初版的 46%，整台嵌在右侧木框上：底座与边框等宽（90 毫米），沿边框中心线摆放并压进木面约 4 毫米，上沿加两道黄铜压条。两侧各两根管沿桌边通向座位。橙色段码左屏对手 KURO，右屏玩家 REI。姓名和每点 100 cc 是开发暂定值。显示净损失，回血会减少读数，1200 cc 出局，同时归零平局重赛。二维原型仍用旧表现。
- 保留本机三组共 18 条原角色语音，默认 hisa，V 切换。音乐与语音分开。仅供本地使用的原声版勿分发。Esc 暂停，M 静音，支持分轨音量、减弱特效和首次引导。暂停面板可二次确认后返回开始菜单，结算页也有返回入口，不必关闭进程。

## 改动入口

| 需求 | 首先查看 |
| --- | --- |
| 菜单、三维场景、共享输入和刷新 | ui/menu.gd、demo/table.tscn、demo/table.gd、根目录 table.gd |
| 发牌、对局、跨局、计分、AI 与道具 | rules/wall.gd、rules/round.gd、rules/match.gd、rules/score.gd、rules/yaku.gd、rules/opponent.gd、rules/items.gd |
| 桌面、牌材质、道具、对手和房间 | demo/desk.gd、assets/models/mahjong/tile28.gd、demo/item_tray.gd、demo/room.gd |
| 动作与结算 | demo/ceremony.gd、demo/tile_motion.gd、riichi_ui.gd、demo/win_reveal.gd、demo/shots.gd、demo/finale.gd |
| 抽血装置 | demo/meter.gd 管尺寸、位置和管路，demo/readout.gd 管字形、换算和泵联动。改名字时同步字形和 demo/table.gd 中的座位提示 |
| 音频、统计和导出 | audio/sfx.gd、audio/shutdown.gd、rules/playtest.gd、tools/pack_windows.py |

## 当前现场和建议顺序

1. **区分工作区与稳定版。** 9149573 已整合桌面、灯光、骰子、道具和背景处理，菜单布局 ui/menu.gd、牌声 WAV 及生成工具尚有独立修改，另有未跟踪的美术检查脚本等。不要整仓暂存。牌桌使用 demo/walnut.gdshader、demo/felt.gdshader 和 ui/patina.gdshader。tests/opponent.gd 加 -- --film 可演示追牌、立直、受创和倒下，后半段直接设置局势。
2. **优先验证稳定性。** 曾反馈打完一小局闪退。c09627e 在稳定副本通过菜单、音频及连续六次流局换局测试，含暂停时重复关闭窗口。原语音和普通 Windows EXE 均完成无窗口发牌及正常退出检查，未再报资源占用。退出修复尚不能解释此前的换局闪退。建议用独立 EXE 实战和牌、流局、跨局和终局，保留退出码及独立日志，另在干净 Windows 机器复测。
3. **再评估节奏。** 项目规划记录同组种子各 256 场模拟，带道具平均 14.637 小局，无道具 7.582 小局。先收集真人场长、道具使用和计数器可读性反馈，再决定是否调整。目标整场 20 至 40 分钟，尚未实测确认。更多对手属于后续计划。

## 本机常用命令

在 E:\AIgame 的 PowerShell 执行。以下测试针对主工作区，稳定版可把 --path . 换成 --path E:/AIgame-stable。截图命令会打开窗口。

    $godot = '.\.tools\Godot_v4.5.1-stable_win64_console.exe'
    & $godot --headless --path . --script res://tests/round_transition.gd
    & $godot --headless --path . --script res://tests/table_test.gd -- --perspective
    & $godot --path . --script res://tests/meter.gd -- --capture

打包读取 Git HEAD，未提交的代码不会进入 EXE。本机需要 .tools 下的引擎、对应的 Windows x64 导出模板及许可文件。第一条构建本机原声版，第二条构建排除原人物语音的版本。

    python tools/pack_windows.py --exe --local-voices
    python tools/pack_windows.py --exe
