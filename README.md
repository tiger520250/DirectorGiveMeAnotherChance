# DirectorGiveMeAnotherChance-
《导演，再给我一次机会！》是一个伪人做的游戏

用一根手指操纵演员，先站稳，再把这场戏演完。

![八百双眼睛 · 主菜单](docs/art/main-menu.png)

当前阶段：**身体排练室与道具室 · 可玩原型**。用 Godot 4.7.1 打开 [project.godot](director-give-me-another-chance/project.godot)，按 F5，从「开始排练」入场。主场景是 [theatre.tscn](director-give-me-another-chance/theatre/theatre.tscn)。

![道具室](docs/art/prop-room.png)

沿舞台向右走进道具室，也可以站稳后点路牌快移。碰杯把松手握住，家具轻放支撑、按住等金圈满再松手抓取。点「智能抓取」切换为「按钮抓取」。在[道具室说明](docs/props.md)查看双手搬箱、坐椅子和换贴图的方法。

- 鼠标左键或单指按住手、脚、膝、肘、头或躯干拖动。轻点部位或戏票上的任务可查看提示；出现重叠标签时，滑向所需部位再接着拖。
- 双脚交替移动，往左上楼要先把鞋抬过台阶。压低单膝跪地，横拖躯干再拉回直立完成鞠躬。摔倒后上提躯干。
- 「换装」保留姿势；「归位」恢复站姿并保留已划掉的项目；「退场」返回主菜单，下次入场重新记录。两套皮肤独立预览仍可运行 [wardrobe.tscn](director-give-me-another-chance/actors/wardrobe.tscn)。

在 `director-give-me-another-chance` 目录用 Godot 控制台程序运行 `godot --headless --fixed-fps 60 --script res://checks/rehearsal_check.gd` 和 `godot --headless --script res://checks/wardrobe_check.gd` 可回归排练与换装。Windows 下请将 `godot` 换成本机可执行文件路径。排练检查以 `Rehearsal check: 0 failures` 结束。

- [游戏设计基线](docs/design.md)：核心约束、阶段划分与《最后一封信》。
- [阶段零动作规格](docs/rehearsal.md)：十个控制点、姿态保持、失衡恢复与验收动作。
- [美术设定](docs/art-direction.md)：舞台构图、角色拆件、交互反馈与可编辑样张。

