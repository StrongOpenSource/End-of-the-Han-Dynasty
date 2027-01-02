# 汉末.起源

《汉末.起源》是一款以东汉末年黄巾之乱为背景的 2D 塔防 / 守城游戏，使用 Godot 4.8 与 GDScript 4 开发。游戏美术基于 [Kay Lousberg](https://kaylousberg.com) 的 KayKit 低多边形素材（CC0），角色、城墙与场景离线预渲染为 2D 序列帧，音效由脚本合成，字体使用 CEF Fonts CJK 子集（SIL OFL 1.1，已更名为 Hanmo Hand），不依赖额外的运行时组件。

游戏中，玩家负责守卫一座孤城：城墙上的弓弩手自动射击，关羽在阵前拦截敌军，玩家可招募武将、施放计策，抵御持续来袭的敌人。每十波会出现一名首领。

主城城墙上预设了 15 个将位，可同时布防多名**守城武将**：招募的守城武将自动登城，也可在武将卡上点击「登城 / 撤下」，或直接点击城墙上的空将位与武将进行调整。将位已满时，新招募的守城武将暂居后备。现有 15 名守城武将分属四类：以张飞、赵云、黄忠、诸葛亮、甘宁、夏侯惇、于吉、貂蝉为代表的攻击型，以曹操、小乔、荀彧为代表的增益型（提升全军伤害与攻速、缩短技能冷却，或提供被动光环），以左慈、孙策、刘备为代表的召唤型（召出符兵、江东子弟、弓义从协同作战），以及负责修墙的辅助型华佗。

在城墙外阵前迎敌的关羽为**出阵武将**：他会自动索敌，在驻守位与最远推进线之间移动迎敌，不会一路追到战场最右侧；没有目标时返回阵前驻守位。召唤类守城武将召出的小兵同样属于出阵单位，各自拥有索敌范围与最远推进距离。

在线试玩：[https://hanmo.v6.rocks/](https://hanmo.v6.rocks/)

![营地首页](docs/screenshots/camp.png)

![标题界面](docs/screenshots/title.png)

| 战斗与计策 | 招贤纳士 |
| --- | --- |
| ![战斗与计策](docs/screenshots/battle.png) | ![招贤纳士](docs/screenshots/heroes.png) |

![主城将位与武将技能](docs/screenshots/castle.png)

以上截图均取自游戏实际运行画面。`tests/screenshots/` 中另存有首领波、模组管理面板，以及启用示例模组后的贴图武将等画面。

## 运行

需要 Godot 4.8 标准版，工程仅使用 GDScript。可将 `godot` 加入 PATH，或直接指定 Godot 可执行文件路径：

```bash
godot --path .

# Windows 控制台版示例：
# "C:\path\to\Godot_v4.8-stable_win64_console.exe" --path . --resolution 1280x720
```

工程以 1280×720 为基准分辨率，采用横屏布局，同时支持鼠标与触屏操作。界面控件适配触控，卡牌数量随内容数据自动调整。主场景仅保留入口节点，场景树由 `scripts/main.gd` 构建。

如需修改游戏内容，可使用本地内容后台：

```bash
# 双击 tools/admin/启动管理后台.bat
# 或通过命令行启动：
python tools/admin/server.py
```

默认访问地址为 http://127.0.0.1:8765/ 。后台仅依赖 Python 标准库，无需安装额外组件；将 `GODOT_BIN` 指向 Godot 4.8 可执行文件后，可在后台直接调用 Godot 进行内容校验。关闭命令行窗口后服务停止。

## 网页试玩版

导出 Web 构建并在本地预览：

```bash
# 先将 Godot 4.8 路径写入 .env（可参考 .env.example），然后构建并自动打开预览：
python tools/build_web.py --open

# 也可以先构建，再单独启动预览服务：
python tools/build_web.py
python tools/serve_web.py
```

Windows 下也可以直接双击 `tools/预览网页版.bat`。浏览器打开 http://127.0.0.1:8080/ 即可试玩。手机与电脑处于同一局域网时，可运行 `python tools/serve_web.py --host 0.0.0.0`，再访问终端打印的局域网地址。`build/web/` 是完整的静态站点，可直接部署到任意静态托管平台。

## 操作与玩法

- 打开游戏直接进入营地（首页）。左侧建筑（屯田、连弩、破甲、出阵武将）与右上两块大牌（强弓、城防）花铜钱强化；右侧方格是招贤、宝物、计策、军情、战绩、帮助。
- 点右下「战斗」迎敌，打完一波回到营地；「重试」再打上一波赚铜钱。战斗中右下角换成计策按钮。
- 左下圆钮：音效、计策自动/手动、自动/手动出战、速度、存档。开启「自动出战」后，整备倒计时结束自动开战，提前点「战斗」按剩余时间获得赏金。
- 在「招贤」中招募或升级武将，「登城 / 撤下」调整布阵；城楼共 15 个将位（5 层 × 3），也可直接点将位上下阵，格子上方蓝条是技能冷却。
- 计策按钮对应 `Q/W/E/R` 或 `1/2/3/4`；`空格` / `Esc` 暂停或继续，`F` 切换 1x / 2x / 3x 速度。
- 关闭游戏时自动存档，下次启动后可选择「继续守城」。

敌人从右侧进攻，仅当进入带旗帜的射程线（x = 836）后，才会受到弓弩手与守城武将的攻击。出阵武将关羽在城墙外阵前自动索敌，会在驻守位与最远推进线之间移动拦截敌军，敌军也会停在他面前与其交战；关羽负伤倒下的 6 秒内，敌军才会转而攻击城墙。城墙耐久归零即判定城破。城破后守城进度（铜钱、强化、武将）会保留：普通波次失利可自该波重试；首领波失利可再战首领，也可退回上一普通波次积攒资源。

铜钱可用于升级强弓、连弩、破甲、城防、出阵武将（关羽）与屯田（增加每波过关收入）。每次击退首领波可在三件宝物中任选其一，本局永久生效、可叠加。顶栏「自动计策」（或按 `A`）开启后，敌军成群或首领在场时会自动施放已解锁的计策。15 名守城武将招募后自动施放技能：攻击型武将分别以齐射、范围重击、连锁雷击、范围法术等方式伤敌，其中貂蝉的「倾城」还会减速命中的敌群，于吉的雷击附带短暂眩晕；曹操的「乱世奸雄」提升全军伤害与攻速，小乔的「天香」大幅提升攻速并缩短武将技能冷却，荀彧的「王佐之才」为被动光环，直接提高弓弩伤害与暴击率并降低武将冷却；左慈、孙策、刘备可召唤近战或远程小兵前出作战，小兵作为出阵单位拥有自己的索敌范围与最远推进距离，并有存在时间与同时在场数量上限。火攻、落石、箭雨、战鼓为主动计策，其中箭雨在第 4 波解锁，战鼓在第 7 波解锁。每 10 波出现一名首领，依次为张角、华雄、吕布、董卓、天公将军，之后循环并继续按比例成长。

事件由 `trigger + conditions + actions` 组成，支持一次性、冷却与周期触发，条件涵盖波次、货币、城墙比例、击杀、时间、等级与概率等。存档位于 `user://save.json`，主存档损坏时会自动回退至备份。

## 美术素材

`assets/sprites/` 全部由脚本生成，修改角色造型或场景后重新渲染即可（需要 Godot 4.8、Python 与 Pillow；Linux 无显示器时还需 `xvfb`）：

```bash
python tools/fetch_kaykit.py   # 首次：下载 KayKit 源素材到 tools/kaykit_src/（不入库）
python tools/build_kaykit.py   # 渲染角色、场景、头像，并重写 content/visuals.json
```

角色由哪些部件、颜色和配件组成见 `tools/kaykit/units.gd`，胡须、头巾、翎子、青龙偃月刀等汉末特征件见 `tools/kaykit/props.gd`，城墙与远景见 `tools/render_kaykit_scene.gd`。注意：完整渲染会覆盖 `content/visuals.json`，手工添加的记录请放在模组里。

## 内容与模组

关卡、武将、敌人、计策、货币、公告与事件均定义在 `content/*.json` 中：`config.json` 保存布局与基础属性，`currencies.json`、`upgrades.json`、`heroes.json`、`skills.json`、`enemies.json`、`levels.json`、`notices.json`、`events.json` 分别对应各类内容，`visuals.json` 定义角色序列帧（内置部分由脚本生成），`relics.json` 定义首领战宝物。

多数内容只需新增一条数据即可生效：在 `heroes.json` 中追加武将记录，底栏会自动生成对应卡牌；在 `skills.json` 中填写按键与动作，会生成计策按钮；在 `events.json` 中编写触发条件与动作，会新增一条事件规则。完整字段说明与动作、条件列表见 [MODDING.md](MODDING.md)。

模组位于 `mods/<id>/`（包含 `mod.json` 与 `content/`），可在标题界面的「模组管理」中启用或停用；玩家自制模组可放置于 `user://mods/<id>/`。基础包与模组使用同一套合并与校验流程：相同 id 覆盖，新 id 追加，`{"remove": true}` 表示删除；无效记录会被单独丢弃并报告错误，不影响其余内容。`mods/example_mod` 提供了完整示例，包含军功货币、太史慈及若干事件与公告。

### 贴图视觉层

默认情况下，角色使用内置的 KayKit 序列帧。如需替换为自己的贴图，可在 `visuals.json` 中按角色的 `visual` id 注册贴图：

```json
[
  {
    "id": "taishi_ci", "kind": "sheet",
    "texture": "res://mods/example_mod/sprites/taishi_ci.png",
    "frame": {"w": 32, "h": 44},
    "anim": {"idle": {"row": 0, "frames": 2, "fps": 2.5}, "attack": {"row": 1, "frames": 2, "fps": 8}},
    "anchor": [0.5, 1.0], "scale": 2.0, "filter": "nearest"
  }
]
```

支持单图、网格序列帧，以及 TexturePacker JSON Hash / Aseprite 导出的图集。动画名称为 `idle / walk / attack / down`，缺失时会回退至前一个可用动画。贴图路径可使用 `res://` 或 `user://`；贴图缺失或配置错误时，角色会改用内置通用造型。示例模组中的太史慈采用像素序列帧，启用后可在城墙上显示。

## 数值与平衡


全部数值均位于 `content/` 目录。运行 `python tools/gen_wave_spec.py` 会使用与游戏相同的波次算法生成 `tools/td_spec.json`，可用于曲线检查。

## 测试与校验

```bash
GODOT="${GODOT_BIN:-godot}"

"$GODOT" --headless --path . --import
"$GODOT" --headless --path . --script res://tests/test_logic.gd
"$GODOT" --headless --path . --script res://tests/test_game.gd
"$GODOT" --headless --path . --script res://tests/test_ui_input.gd
"$GODOT" --headless --path . --script res://tools/validate_content.gd
```

当前测试结果：`test_logic.gd` 4243 项、`test_game.gd` 467 项、`test_ui_input.gd` 72 项全部通过，内容校验 0 error / 0 warning。`test_logic.gd` 同时检查字体子集是否覆盖全部界面文案。需要重新生成截图时，可运行 `tests/capture.gd`。测试会自动备份并恢复存档与模组状态。

## 目录结构

```text
End-of-the-Han-Dynasty/
├── .github/workflows/     web-demo.yml：推送到 main 后自动导出并发布到 GitHub Pages
├── .env.example           本地 Godot 路径配置示例（复制为 .env）
├── export_presets.cfg     Web 导出预设
├── project.godot          工程配置（1280×720、横屏、GL Compatibility）
├── scenes/Main.tscn       入口场景
├── content/               基础内容包（JSON）
├── mods/example_mod/      内置示例模组
├── scripts/
│   ├── core/              ContentDB、模组加载、事件、动作、贴图解析
│   ├── modules/           各内容模块
│   └── ...                战斗、视图、HUD、存档
├── assets/                字体子集、敌人序列帧、许可说明与程序化音效
├── tools/                 资源生成、波次规格、内容校验、内容后台、Web 构建与预览
├── tests/                 逻辑 / 集成 / UI 测试与截图脚本
├── docs/screenshots/      README 用图
└── MODDING.md             内容与模组开发指南
```
