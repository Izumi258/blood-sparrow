吃碰杠语音包

来源：https://github.com/Gr1t258/Mahjong/tree/main
目录结构：每位配音者一个文件夹，文件名格式 <人>_<动作>.mp3。
- hisa：hisa_chi / hisa_pon / hisa_kan
- kai：kai_chi / kai_pon / kai_kan
- sakurai：sakurai_chi / sakurai_pon / sakurai_kan

只下载并接入了吃、碰、杠三个动作；仓库里同一目录下的 rich（立直）、ron（荣和）、
tumo（自摸）暂未使用，后续需要 `rich/ron/tumo` 音效时按同样命名补入即可。

切换方式：audio/sfx.gd 顶部 CALL_DEFAULT 指定默认语音包；运行中按 `V` 循环切换，
底部提示条会显示当前语音包。文件缺失时自动回落到合成的牌声，不会静音。

授权状态：该仓库没有 LICENSE 与 README，未声明授权范围，默认视为保留所有权利。
当前仅用于本地试玩原型；导出或发布前需要联系作者取得许可，或替换为已授权/原创语音。
