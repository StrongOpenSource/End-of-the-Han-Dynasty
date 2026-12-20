# 汉末.起源

《汉末.起源》是一款以东汉末年黄巾之乱为背景的 2D 塔防 / 守城游戏，使用 Godot 4.8 与 GDScript 4 开发。游戏美术采用运行时矢量绘制，音效由脚本合成，字体使用 CEF Fonts CJK 子集（SIL OFL 1.1，已更名为 Hanmo Hand），不依赖额外的运行时组件。

游戏中，玩家负责守卫一座孤城：城墙上的弓弩手自动射击，关羽在阵前拦截敌军，玩家可招募武将、施放计策，抵御持续来袭的敌人。每十波会出现一名首领。

在线试玩：[https://hanmo.v6.rocks/](https://hanmo.v6.rocks/)

![标题界面](docs/screenshots/title.png)

| 战斗与计策 | 招贤纳士 |
| --- | --- |
| ![战斗与计策](docs/screenshots/battle.png) | ![招贤纳士](docs/screenshots/heroes.png) |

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

项目内置 GitHub Actions 工作流 `.github/workflows/web-demo.yml`：推送到 `main` 分支后，会自动导出并发布到 GitHub Pages。首次使用时，需要在仓库 `Settings → Pages` 中将 `Source` 设为 `GitHub Actions`；此后每次推送游戏内容、脚本或资源变更，试玩地址都会自动更新。

## 操作与玩法

- 底栏卡牌用于切换「城防强化」与「招贤纳士」。
- 计策按钮对应 `Q/W/E/R` 或 `1/2/3/4`；`空格` / `Esc` 暂停或继续，`F` 切换 1x / 2x / 3x 速度。
- 备战阶段可点击顶栏「迎战」提前开始战斗，并按剩余备战时间获得赏金。
- 关闭游戏时自动存档，下次启动后可选择「继续守城」。

敌人从右侧进攻，仅当进入带旗帜的射程线（x = 660）后，才会受到弓弩手与墙上武将的攻击。关羽位于阵前，优先拦截敌军；其负伤倒下的 6 秒内，敌军才会转而攻击城墙。城墙耐久归零即判定城破。城破后守城进度（铜钱、强化、武将）会保留：普通波次失利可自该波重试；首领波失利可再战首领，也可退回上一普通波次积攒资源。

铜钱可用于升级强弓、连弩、破甲、城防与主将。张飞、赵云、黄忠、诸葛亮、华佗招募后会自动施放技能；火攻、落石、箭雨、战鼓为主动计策，其中箭雨在第 4 波解锁，战鼓在第 7 波解锁。每 10 波出现一名首领，依次为张角、华雄、吕布、董卓、天公将军，之后循环并继续按比例成长。

事件由 `trigger + conditions + actions` 组成，支持一次性、冷却与周期触发，条件涵盖波次、货币、城墙比例、击杀、时间、等级与概率等。存档位于 `user://save.json`，主存档损坏时会自动回退至备份。

## 内容与模组

关卡、武将、敌人、计策、货币、公告与事件均定义在 `content/*.json` 中：`config.json` 保存布局与基础属性，`currencies.json`、`upgrades.json`、`heroes.json`、`skills.json`、`enemies.json`、`levels.json`、`notices.json`、`events.json` 分别对应各类内容，`visuals.json` 用于可选的贴图定义。

多数内容只需新增一条数据即可生效：在 `heroes.json` 中追加武将记录，底栏会自动生成对应卡牌；在 `skills.json` 中填写按键与动作，会生成计策按钮；在 `events.json` 中编写触发条件与动作，会新增一条事件规则。完整字段说明与动作、条件列表见 [MODDING.md](MODDING.md)。

模组位于 `mods/<id>/`（包含 `mod.json` 与 `content/`），可在标题界面的「模组管理」中启用或停用；玩家自制模组可放置于 `user://mods/<id>/`。基础包与模组使用同一套合并与校验流程：相同 id 覆盖，新 id 追加，`{"remove": true}` 表示删除；无效记录会被单独丢弃并报告错误，不影响其余内容。`mods/example_mod` 提供了完整示例，包含军功货币、太史慈及若干事件与公告。

### 贴图视觉层

默认情况下，角色由矢量绘制。如需替换为位图，可在 `visuals.json` 中按角色的 `visual` id 注册贴图：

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

支持单图、网格序列帧，以及 TexturePacker JSON Hash / Aseprite 导出的图集。动画名称为 `idle / walk / attack / down`，缺失时会回退至前一个可用动画。贴图路径可使用 `res://` 或 `user://`；贴图缺失或配置错误时，角色会继续使用矢量造型。示例模组中的太史慈采用像素序列帧，启用后可在城墙上显示。

## 数值与平衡

全部数值均位于 `content/` 目录。运行 `python tools/gen_wave_spec.py` 会使用与游戏相同的波次算法生成 `tools/td_spec.json`，可用于曲线检查。当前配置下，前 30 波压力约为 0.74，第 30 波首领约为 0.99，需要玩家将计策保留给首领。

无头自动试玩（按固定优先级购买升级与武将，场上达到 5 人后施放战鼓与箭雨）可推进至第 30 波，取得 674 次击杀，最终因城墙未升级而失败；玩家升级若干次城防，或将计策留给首领，即可通过。此后进入无尽波次。

## 测试与校验

```bash
GODOT="${GODOT_BIN:-godot}"

"$GODOT" --headless --path . --import
"$GODOT" --headless --path . --script res://tests/test_logic.gd
"$GODOT" --headless --path . --script res://tests/test_game.gd
"$GODOT" --headless --path . --script res://tests/test_ui_input.gd
"$GODOT" --headless --path . --script res://tools/validate_content.gd
```

当前测试结果：`test_logic.gd` 3812 项、`test_game.gd` 198 项、`test_ui_input.gd` 61 项全部通过，内容校验 0 error / 0 warning。`test_logic.gd` 同时检查字体子集是否覆盖全部界面文案。需要重新生成截图时，可运行 `tests/capture.gd`。测试会自动备份并恢复存档与模组状态。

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
├── assets/                字体子集、字体许可与程序化音效
├── tools/                 资源生成、波次规格、内容校验、内容后台、Web 构建与预览
├── tests/                 逻辑 / 集成 / UI 测试与截图脚本
├── docs/screenshots/      README 用图
└── MODDING.md             内容与模组开发指南
```
