@tool
extends RefCounted

# Rows follow the close-ups in editor_guide.png, left to right.
const TILE := Vector2(280, 144)
const LESSONS := [
	["剧名与角色",
		"点「目录 → 剧本与角色」，把剧名填成“让我来”，先用默认的主角。",
		"点「完成」回去编辑。再开图文说明会接着这一页。"],
	["拆分台词",
		"点「素材 → ＋ 台词」，保留名称“新台词”。在词语框输入：让 我 来",
		"两个空格把这句拆成三个可选的词。写好后还要添加分支。"],
	["添加分支",
		"点「剧情连线」，找到开场卡片，点底部的「＋ 添加分支」。",
		"一条分支回答两件事：玩家做什么？完成后去哪？"],
	["选择条件",
		"在「表演」里选「说台词」，演员用主角。再选「新台词　让我来」。",
		"素材名用来找台词，词语框里的内容才是玩家要说的。"],
	["指定去向",
		"在「接下来演什么？」下点「谢幕」。回看开场卡，应出现“主角说出『让我来』→ 谢幕”。",
		"想继续故事，选下一段，或连接到已有段落。"],
	["保存与试演",
		"从「更多」打开「检查剧本」。保存后点「试演」，进入说话特写，依次点让、我、来。",
		"按箭头逐词拉动嘴唇。只选词不会谢幕。卡住时点「查看判定」。"],
	["分幕与分场",
		"在「目录」点「＋ 幕」或「＋ 添加一场」。到上一段添加分支，指定新场里的段落。",
		"同幕换场会延续演员和道具。跨幕接物，在下一幕选演员，勾选「接续上一幕 → 保留手持道具」。"],
	["左右与上下换景",
		"在「开场布置」里调「舞台长度」扩展左右空间。展开「分屏布景」，切到「本场换景」。",
		"点「全览」跳到其他屏。拖空白移动视野，放大后能上下看。调「本场所在楼层」只升降纸景，不改变地面。"],
	["触碰与走入",
		"在「开场布置」添加判定区域，拖到机关上，拉金色方块调大小。长按重叠物件可选层。进入判定选「任一手掌」。",
		"再给出发段落加「进入区域」分支，选同一区域。要整个人走到门口，改选「身体中心」。"],
	["动作与镜像",
		"从「素材 → ＋ 动作」进入。拖动摆姿势，轻点关节改判定。摆好后点「定格为目标」，核对右侧剪影，再点「保存目标」。",
		"镜像会左右对调全身。一脚着地、另一脚离地时，换脚也行，双脚着地不行。"],
	["选择与后果",
		"给同一段加两条分支：“我喝的”和“猫喝的”各接一段。分别试演两次，看走向是否不同。",
		"想让后面的幕记住选择，用「设置变量」记录，在后续幕保留该变量，再用「变量比较」分流。"],
	["开演戏单与分享",
		"进「开演戏单」选幕，在手记里分行写剧情、动作、台词，核对预览。上方可换试演角色，不改正式选角。",
		"保存后点「更多 → 导出」。对方在工坊点「导入作品包」打开 .playbook。"],
]

var page := 0

func show_panel(desk) -> void:
	var pages := {}
	for i in LESSONS.size():
		pages[str(i)] = "%02d  %s" % [i + 1, LESSONS[i][0]]
	desk._option("", pages, str(page), _turn.bind(desk))
	var nav: HBoxContainer = desk._row(desk.props)
	var prev: Button = desk._button(nav, "上一页", _turn.bind(str(page - 1), desk))
	var forward: Button = desk._button(nav, "下一页", _turn.bind(str(page + 1), desk), true)
	prev.disabled = page == 0
	forward.disabled = page == LESSONS.size() - 1
	prev.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	forward.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var crop := AtlasTexture.new()
	crop.atlas = load("res://workshop/ui/editor_guide.png")
	crop.region = Rect2(Vector2(page % 3, floori(page / 3.0)) * TILE, TILE)
	crop.filter_clip = true
	var photo := TextureRect.new()
	photo.texture = crop
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	photo.custom_minimum_size.y = TILE.y
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desk.props.add_child(photo)
	# Keep the instruction visible above the fold on short screens.
	for i in [1, 2]:
		var line: Label = desk._label(desk.props, LESSONS[page][i], desk.GOLD if i == 1 else desk.MINT, 16)
		line.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if i == 1: desk.props.move_child(line, 2)

func _turn(index: String, desk) -> void:
	page = clampi(int(index), 0, LESSONS.size() - 1)
	desk._inspect("guide")
	desk.props.get_parent().scroll_vertical = 0
