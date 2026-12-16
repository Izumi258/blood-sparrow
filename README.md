# 死和 · 起手试局

Windows 中文原型，使用 Godot 4.5.1 stable 标准版和 GDScript。当前可从洗牌玩到庄家首次舍牌。

## 开始

本机双击 `启动死和.cmd`。首次在其他电脑上运行时，用 Godot 4.5.1 打开 `project.godot`，按 F5。便携引擎不入库。

1. 点下方手牌，上移并标有“封”的牌将被移除。再点一次取消。中间一排预览保留的牌。
2. 选满四张后点“确认封存”。左侧显示你的四张封存牌，对手只知道数量。确认后无法取回。
3. 东家先摸。你坐庄时，最右侧隔开的牌是新摸的牌，点击任意一张手牌舍出。对手坐庄时会自动出牌。
4. 确认牌墙从 36 减到 35，桌面显示首张宝牌指示牌和一张舍牌。点“同局重试”可用同一副牌试另一种选法，点“重新洗牌”随机换局。

## 测试

在项目目录打开 PowerShell。若自行安装引擎，把第一行改成自己的控制台程序路径。

```powershell
$godot = '.\.tools\Godot_v4.5.1-stable_win64_console.exe'
& $godot --headless --path . --script res://tests/run.gd
& $godot --headless --path . --script res://tests/table_test.gd
& $godot --headless --path . --script res://tests/hand_score.gd
```

第一项验证规则、动作日志复现与牌数守恒。第二项加载主场景，触发按钮并验证双方坐庄和中途重开。第三项独立验证和牌形与伤害档位，尚未接入牌桌。检查每项输出的失败数为 0，且无脚本错误。

规则入口为 `rules/round.gd` 的 `act` 和 `view`。座位 0 为玩家，1 为对手。内存中的 `history` 包括种子、庄家、已接受的动作和摸牌，含隐藏信息，仅供本地调试。对手目前优先保留相邻数牌、对子与赤牌。
