吃碰杠与和牌语音包

来源：https://github.com/Gr1t258/Mahjong/tree/main
目录结构：每位配音者一个文件夹，文件名格式 <人>_<动作>.mp3。
- hisa：chi / pon / kan / rich / ron / tumo
- kai：chi / pon / kan / rich / ron / tumo
- sakurai：chi / pon / kan / rich / ron / tumo

动作含义：chi 吃、pon 碰、kan 杠（明杠/暗杠/加杠）、rich 立直宣言、ron 荣和与抢杠、tumo 自摸。
三组各六个动作共 18 个文件，已全部接入；切换方式见 audio/sfx.gd 顶部 CALL_DEFAULT。
运行中按 `V` 循环切换配音者，底部提示条显示当前人选。某个动作缺文件时：
吃/碰回落到合成牌声，杠回落到合成杠声，荣和/自摸回落到合成的和牌钟声，立直仍有点棒落桌声。

授权状态：该仓库没有 LICENSE 与 README，未声明授权范围，默认视为保留所有权利。
当前仅用于本地试玩原型；导出或发布前需要联系作者取得许可，或替换为已授权/原创语音。
