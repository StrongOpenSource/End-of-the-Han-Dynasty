# 汉末.起源

一款以东汉末年黄巾之乱为背景的 2D 塔防 / 守城游戏，使用 **Godot 4.8 stable** 与 GDScript 4 开发。全部美术为程序化矢量绘制（`_draw()`），全部音效为脚本合成的 WAV，字体为 Noto Serif/Sans SC 子集（SIL OFL），无任何第三方运行时依赖。

**架构上完全数据驱动 + 模块化**：英雄、计策、关卡、货币、公告、事件、敌人、强化全部是 `content/*.json` 里的数据，主代码只解释规则；同时支持模组（`mods/` 与 `user://mods`，游戏内「模组管理」面板开关）。新增内容通常只改 JSON，不改 `scripts/`。详见 [MODDING.md](MODDING.md)。

**配套本地管理后台**：`tools/admin/` 是一个只依赖 Python 标准库的 Web 后台，图形化增删查改基础内容与模组（结构化表单 + JSON 双模式、合并预览、字段参考、调用无头 Godot 做真实校验），详见下方「管理后台」与 MODDING.md 第 10 节。

**美术素材**：默认全部由运行时矢量绘制（`_draw()`），不依赖任何图片；同时提供可选的**贴图视觉层**（`content/visuals.json` + `VisualLibrary`），支持 PNG / WebP 单图、网格序列帧与图集（TexturePacker / Aseprite 帧表），模组可自带 `sprites/` 覆盖任意 `visual`，未定义或贴图缺失时自动回退到矢量绘制。

## 游戏截图

![标题界面](docs/screenshots/title.png)

| 战斗与计策 | 招贤纳士 |
| --- | --- |
| ![战斗与计策](docs/screenshots/battle.png) | ![招贤纳士](docs/screenshots/heroes.png) |

> 全部截图均为游戏内实时渲染（`tests/screenshots/` 另有首领波、模组面板、启用示例模组后的像素贴图武将等更多画面）。

## 运行

```bash
# 需要 Godot 4.8（标准版即可，工程只用 GDScript）。
# 把 godot 换成你的 Godot 4.8 可执行文件路径，或先把 Godot 加入 PATH：
godot --path .

# 例如 Windows 控制台版：
# "C:\path\to\Godot_v4.8-stable_win64_console.exe" --path . --resolution 1280x720
```

### 管理后台（增删查改内容与模组）

```bash
# 方式一：双击 tools/admin/启动管理后台.bat
# 方式二：命令行启动（自动打开浏览器，默认 http://127.0.0.1:8765/ ，端口占用自动顺延）
python tools/admin/server.py
python tools/admin/server.py --port 9000 --no-open   # 可选参数：--no-open 不自动开浏览器，--verbose 打印访问日志
```

打开后左侧导航：**概览 / 校验中心 / 货币·强化·武将·敌人·计策·公告·事件 / 关卡 / 配置·内容包 / 模组管理 / 合并预览 / 字段参考**。改动直接写回磁盘上的 `content/*.json`、`mods/<id>/` 与 `user://mods.json`；关闭命令行窗口即停止。无需安装任何第三方包（Python 3.10+ 标准库），检测到环境变量 `GODOT_BIN` 或 PATH 中的 `godot` 时还可一键「Godot 实测校验」（`GODOT_BIN` 指向 Godot 4.8 可执行文件即可）。

主场景：`res://scenes/Main.tscn`（整个场景树在 `scripts/main.gd` 中搭建，`.tscn` 仅保留入口节点）。基准分辨率 1280×720，`stretch = canvas_items / expand`，GL Compatibility 渲染器。面向手游横屏：`project.godot` 已设 `window/handheld/orientation="landscape"` 与 `input_devices/pointing/emulate_touch_from_mouse=true`（桌面鼠标与触屏都能操作），UI 全部是触控友好的大按钮并随内容数量自适应布局。

## 操作

| 操作 | 说明 |
| --- | --- |
| 点击底栏卡牌 | 城防强化 / 招贤纳士（两个页签，卡牌数量随内容自动生成） |
| 点击计策按钮，或 `Q` `W` `E` `R` / `1` `2` `3` `4` | 火攻、落石、箭雨、战鼓（按键由 `skills.json` 决定） |
| `空格` / `Esc` | 暂停 / 继续 |
| `F` 或顶栏「速度」 | 1x → 2x → 3x 切换 |
| 顶栏「迎战」 | 备战期提前开战，按剩余备战秒数领取赏金 |
| 顶栏「音效」/ 暂停面板「音效」 | 静音开关 |
| 标题界面「模组管理」 | 查看 / 启用 / 停用模组，立即重载内容 |
| 关闭窗口 | 自动存档（正在进行的战局可「继续守城」） |

## 玩法

- **战场**：横向城墙防线，敌军从右侧列队进攻。城墙上 6 名弓弩手自动射击；主将 **关羽** 站在阵前拦截，敌军会先围攻关羽，关羽负伤倒下 6 秒期间敌军才会冲到城墙下砍墙；城墙被砍破即「城破」。
- **射程边界**：弓弩手与墙上武将只攻击进入 `archers.range_x`（画面中带小旗的虚线，x = 660）以内的敌人。敌军从右缘走到虚线之前不会受到攻击——所以「让敌人在射程内死得够快」是核心压力，也让主将的拦截位置变得关键。
- **城防强化**（铜钱升级，5 条线，`content/upgrades.json`）：
  - 强弓：弓弩手伤害 +5
  - 连弩：射击间隔 -6%（乘算，下限 0.05 秒）
  - 破甲：破甲 +5%（无视护甲）且暴击率 +2%（暴击 ×1.8；上限 80% / 65%）
  - 城防：城墙上限 +140，同时立刻修复 140
  - 主将：关羽生命 +30、武力 +8（并回复主将）
- **招贤纳士**（墙上武将，`content/heroes.json`，可招募后继续升级；冷却结束时自动施放）：
  - 张飞「燕人怒吼」：震伤并眩晕关羽周围 168 范围内的敌军
  - 赵云「龙胆」：高频突刺最前的敌军
  - 黄忠「百步穿杨」：贯甲劲箭贯穿一列最多 4 名敌军
  - 诸葛亮「火计」：火符轰击射程内最密集的敌群并点燃
  - 华佗「青囊」：定时修缮城墙，并小幅回复关羽生命
- **计策**（主动技能，`content/skills.json`，冷却独立）：火攻（持续灼烧最密集敌群）、落石（全场伤害并眩晕）、箭雨（5 秒射速 ×2.2 并额外落箭）、战鼓（8 秒全军伤害 ×1.5、攻速 ×1.4）。箭雨第 4 波解锁，战鼓第 7 波解锁。计策需要场上有敌军才能施放。
- **波次与首领**（`content/levels.json` + `content/enemies.json`）：波次无上限。每 10 波为首领波：张角（第 10 波）、华雄（20）、吕布（30）、董卓（40）、天公将军（50），之后循环并继续按 `scaling.hp` 成长。30 波构成完整战役弧线，30 波之后为无尽挑战。
- **敌人**：黄巾流寇（基础步兵）、流民飞贼（高速低血）、黄巾力士（重甲慢速）、西凉铁骑（高速中甲）、董卓盾卫（高护甲）、太平妖道（定期治疗周围友军），以及 5 名首领。
- **公告**（`content/notices.json`）：标题界面右侧「军情榜」按优先级显示世界公告；局内 toast / 横幅由事件触发。
- **事件**（`content/events.json`）：`trigger + conditions + actions`，支持一次性（`once`，随存档保存）、冷却（`cooldown`）、周期（`trigger: "interval"` + `every`）与各种条件（波次、标记、货币、城墙比例、击杀、时间、等级、概率、负载字段、关卡）。
- **存档**：`user://save.json`，版本 2（多货币 + 标记 + 已触发事件/已看公告 + 运行时长），带 v1→v2 自动迁移；写入采用「临时文件 → 旧档轮换为 `.bak` → 重命名」的崩溃安全流程，主档损坏时自动回退 `.bak`；拒绝读取更高版本存档。

## 模块化架构

```
content/*.json ─┐
                ├─► ContentDB（叠加/深合并/删除 → 校验 → 配置镜像）
mods/*/content ─┘        │
                         ├─► CurrencyModule / UpgradeModule / HeroModule / SkillModule
                         ├─► EnemyModule / StageModule / NoticeModule
                         └─► main.gd + hud.gd + 视图（只读模块 API，无硬编码内容）
main.gd 发出 gameplay trigger ─► EventEngine（trigger + conditions + once/cooldown/interval）
                                      └─► ActionRunner（声明式动作：伤害/治疗/特效/音效/货币/标记/事件/刷怪）
```

| 内容表 | 模块 | 说明 |
| --- | --- | --- |
| `content/currencies.json` | `CurrencyModule` | 货币、上限、主货币、多货币花费与奖励、格式化 |
| `content/upgrades.json` | `UpgradeModule` | 强化线、花费曲线、声明式属性效果、城墙/主将回复 |
| `content/heroes.json` | `HeroModule` | 武将、招募/升级花费、解锁、自动技能（动作列表） |
| `content/skills.json` | `SkillModule` | 计策、按键/冷却/解锁/花费、动作列表 |
| `content/enemies.json` | `EnemyModule` | 敌人/首领属性、配色、`visual` 造型、波次缩放 |
| `content/levels.json` | `StageModule` | 关卡（defaults 深合并）、波次组成、首领轮换、生成时间表、预览文本 |
| `content/notices.json` | `NoticeModule` | 标题军情榜、局内 toast / 横幅、`{key}` 模板 |
| `content/events.json` | `EventEngine` | 事件规则（触发时机 / 条件 / 动作） |
| `content/visuals.json` | `VisualLibrary` | 可选贴图视觉层：`single` / `sheet` / `atlas`，按 `visual` 键替换矢量绘制 |
| `content/config.json` | `ContentDB` 镜像 | 布局、主将、弓手、站位、基础属性、提前迎战奖励 |

**增删查改示例**（详见 [MODDING.md](MODDING.md)）：

- 加英雄：在 `content/heroes.json` 追加一条记录（含 `ability.actions`）→ 底栏自动多出卡牌、墙上自动多出站位、未知 `visual` 用通用立绘（按 `accent` 上色 + `glyph` 胸字）。
- 加计策：在 `content/skills.json` 追加一条，填 `key` / `cooldown` / `actions` → 自动生成按钮与按键映射。
- 加事件：在 `content/events.json` 写规则，如「第 5 波后每 30 秒 50% 概率给军功」。
- 加货币：在 `content/currencies.json` 加 `merit`，花费写成 `{"gold": 520, "merit": 3}`。
- 加关卡：在 `content/levels.json` 的 `stages` 追加，未写字段继承 `defaults`。
- 删除：直接删记录，或在模组里写 `{"id": "hua_tuo", "remove": true}`。

**贴图视觉层（可选）**：在 `content/visuals.json` 里按 `id`（对应武将 / 敌人的 `visual` 字段）登记贴图，就能把某个角色从矢量绘制换成位图，例如示例模组里的太史慈：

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

- 三种 `kind`：`single`（单张静态图）、`sheet`（网格序列帧：`frame` + `anim.{row, frames, fps}`）、`atlas`（`frames` 支持 `{帧名: {x,y,w,h}}`、TexturePacker JSON Hash 的 `frame` 子对象、Aseprite 导出的数组；`anim.{frames: [帧名…], fps}`）。
- 动画名：`idle` / `walk` / `attack` / `down`，缺失自动回退（attack→walk→idle，walk→idle，down→idle）。已接入：敌人（`enemies.json` 的 `visual`，待机 / 行走 / 攻击）、墙上武将（`heroes.json` 的 `visual`，待机帧动画）与主将（`config.json → main_hero.visual`，待机 / 攻击 / 负伤）。
- `anchor`（归一化锚点，默认 `[0.5, 1.0]` = 脚底）、`offset`（像素偏移）、`scale`（数字或 `[x, y]`）、`filter`（`linear` 默认 / `nearest` 像素画，只作用于该贴图节点，不影响矢量绘制与字体）。
- 贴图路径写 `res://…`（工程内，含内置模组 `res://mods/<id>/sprites/…`）或 `user://mods/<id>/sprites/…`（用户模组；未导入的 PNG / WebP 会按原始图片直接读取，无需编辑器导入）。贴图不存在或记录非法时校验会丢弃该条并报错，节点自动回退矢量绘制。
- 示例素材：`mods/example_mod/sprites/taishi_ci.png`（2×2 像素序列帧，可用 `python tools/gen_demo_sprites.py` 重新生成）+ `mods/example_mod/content/visuals.json`。启用示例模组后太史慈会以像素贴图出现在城墙上，其余角色保持矢量风格。完整字段表与导出方法见 [MODDING.md](MODDING.md) 4.10 节。

**模组**：`mods/example_mod` 是完整示例（军功货币 + 太史慈（含像素序列帧贴图）+ 3 条事件 + 4 条公告）。玩家模组放入 `user://mods/<文件夹>/`（`mod.json` + `content/`），在标题界面「模组管理」一键启停，内容与 HUD 立即重载；坏数据、缺依赖、循环依赖会在面板里按模组列出原因并隔离，不影响其余内容。模组字段、动作/触发器/条件全表见 [MODDING.md](MODDING.md)。

## 数值与平衡

所有数值都在 `content/` 的 JSON 里（`config.json` 的 `base_stats`、`levels.json` 的 `scaling` / `clear_bonus` / 波次公式、`enemies.json` 的敌人属性、`upgrades.json` 的花费与效果）。`tools/gen_wave_spec.py` 直接读取这些内容生成 `tools/td_spec.json`（与 `StageModule` 同一套波次算法的快照，可交给外部的曲线检查 / 模拟脚本使用；曲线检查脚本不在本仓库内）：

```bash
python tools/gen_wave_spec.py
```

当前参数与检查结果：

| 参数 | 值 |
| --- | --- |
| `scaling`：`hp` / `bounty` / `dmg` / `wall_dmg` | 1.168 / 1.10 / 1.075 / 1.04 |
| 起始铜钱（`currencies.json → gold.start`） | 200 |
| 主将基础生命 / 每级 | 220 / +30，复活 6 秒 |
| 城墙上限 / 每级 | 700 / +140 |
| 弓弩手伤害 / 间隔 / 数量 | 14（+5/级）/ 1.15s（×0.94/级）/ 6 |
| 波次人数 | 普通波 `int(7 + 1.1×波次)`（上限 36）；首领波 `int(8 + 0.5×波次)` + 1 首领 |
| 清波赏金 | `25 + 8×波次` 铜钱 |
| 曲线检查模型 | `kill_zone = 232`（射程线 660 到主将拦截线 428 的距离）、`efficiency = 0.55`、参考塔 55 金 / 30 DPS |

检查输出：**0 error，0 warning**，平均压力 前期 0.74 / 后期 0.74，第 30 波 0.99（tight）。`kill_zone` 与 `efficiency` 是按实机试玩校准的：射程机制实装后，该模型预测的「压力接近 0.9 时主将开始被围攻、第 30 波首领逼到城墙」与实际无头自动试玩一致。

无头自动试玩（`tests/test_game.gd` 中内置的朴素 AI：有钱就按固定优先级买最便宜的强化、招将，5 人以上才放战鼓/箭雨）在约 1175 秒内打到第 30 波、674 击杀，最后被第 30 波首领打穿未升级的城墙——玩家只要点过几级城防或把计策留给首领即可通关，之后进入无尽波次。启用示例模组后自动试玩同样稳定推进（并会通过事件获得军功）。

## 目录结构

```
han-castle/
├── .gitignore               忽略 .godot/ 编辑器缓存与 __pycache__ 等本机文件
├── project.godot            工程配置（1280×720、GL Compatibility、默认字体 MSDF、手游横屏与触控模拟）
├── scenes/Main.tscn         入口场景（仅根节点 + main.gd）
├── content/                 基础内容包（全部数值与文本，JSON）
│   ├── pack.json            内容包清单（id / name / version）
│   ├── config.json          布局、主将、弓手、站位、base_stats、提前迎战
│   ├── currencies.json      货币
│   ├── upgrades.json        城防强化
│   ├── heroes.json          墙上武将
│   ├── enemies.json         敌人与首领
│   ├── skills.json          计策
│   ├── levels.json          关卡 defaults 与 stages
│   ├── notices.json         公告（标题军情榜 / 局内 toast / 横幅）
│   ├── events.json          事件规则（trigger + conditions + actions）
│   └── visuals.json         贴图视觉定义（可选；基础包为空，角色默认矢量绘制）
├── mods/example_mod/        内置示例模组「军功犒赏」（军功 / 太史慈 + 像素序列帧贴图 / 事件 / 公告）
├── scripts/
│   ├── core/
│   │   ├── content_db.gd    ContentDB：加载/模组叠加/校验/配置镜像/compute_stats
│   │   ├── mod_loader.gd    ModLoader：扫描 res://mods 与 user://mods、持久化启用状态
│   │   ├── action_runner.gd ActionRunner：声明式动作解释器（KNOWN_OPS 白名单）
│   │   ├── event_engine.gd  EventEngine：trigger / conditions / once / cooldown / interval
│   │   ├── visual_library.gd VisualLibrary：visuals.json → 贴图 / 图集帧 / 动画帧解析（缺失回退矢量）
│   │   └── palette.gd       Palette：全局配色常量
│   ├── modules/
│   │   ├── currency_module.gd  CurrencyModule
│   │   ├── upgrade_module.gd   UpgradeModule
│   │   ├── hero_module.gd      HeroModule
│   │   ├── skill_module.gd     SkillModule
│   │   ├── enemy_module.gd     EnemyModule
│   │   ├── stage_module.gd     StageModule
│   │   └── notice_module.gd    NoticeModule
│   ├── run_state.gd         单局纯数据模型：多货币、波次、升级、武将、标记、事件记忆（RunState）
│   ├── save_manager.gd      版本化原子存档、回退与 v1→v2 迁移（SaveManager）
│   ├── main.gd              主控制器：波次流程、战斗结算、模块调用、事件派发、输入、自动试玩
│   ├── enemy.gd             敌人节点：移动/受击/眩晕/灼烧/治疗 + 按 visual 分派的程序化造型
│   ├── hero_unit.gd         关羽立绘、挥刀、负伤倒计时、战鼓光环
│   ├── castle_view.gd       城墙、女墙、汉旗、火把、弓手、木台、墙上武将（含通用武将造型）、裂纹
│   ├── background.gd        黄昏战场：天空、落日、水墨山脊、远火、云、地面、射程标记、余烬
│   ├── effects.gd           池化特效：飘字、粒子、冲击环、刀光、火区、落石、横幅
│   ├── projectile.gd        箭矢 / 火符投射物（追踪、穿透、暴击、落点灼烧、命中文本）
│   ├── audio.gd             20 个程序化音效的播放池（节流 + 静音）
│   └── hud.gd               全部 UI（代码构建 + Theme）：顶栏（动态货币）、预览、首领血条、动态卡牌、动态计策按钮、标题/模组管理/暂停/城破遮罩、toast
├── assets/fonts/            NotoSerifSC.ttf、NotoSansSC.ttf（按游戏文本子集化，含 content/ 与 mods/ 文本）
├── assets/audio/            20 个程序化 WAV
├── tools/
│   ├── gen_assets.py        子集化字体（扫描 scripts/、content/、mods/）+ 合成音效
│   ├── gen_demo_sprites.py  纯标准库生成示例模组的太史慈像素序列帧 PNG
│   ├── gen_wave_spec.py     读取 content/ 生成 td_spec.json（与 StageModule 同一算法）
│   ├── td_spec.json         30 波曲线检查输入
│   ├── validate_content.gd  无头 Godot 真实加载 ContentDB 并打印 VALIDATE_JSON（管理后台调用）
│   └── admin/               本地内容管理后台（标准库 only）
│       ├── server.py        HTTP 服务 + 内容/模组 CRUD API + 合并校验镜像 + Godot 校验桥接
│       ├── 启动管理后台.bat  双击启动（python server.py）
│       └── web/             前端单页：index.html / app.js / style.css
├── tests/
│   ├── test_logic.gd        数据与规则测试：内容校验、模组叠加/依赖/坏数据隔离、模块 API、事件条件/冷却/周期、RunState 多货币、存档 v2 与 v1 迁移、平衡形态
│   ├── test_game.gd         集成测试：真实 Main 场景、手动战斗、HUD 信号、暂停/调速/静音、提前迎战、四计策、事件规则、存读档、城破重开、示例模组全流程、自动试玩
│   ├── test_ui_input.gd     用合成鼠标点击/键盘事件驱动真实 UI（含模组管理面板启停）
│   ├── capture.gd           真实渲染截图脚本（写入 tests/screenshots/）
│   └── screenshots/         标题、模组管理、战斗、计策、首领波、备战/武将页、暂停、城破、启用模组后的标题与战斗
├── docs/screenshots/        README 展示用截图（title / battle / heroes，带 .gdignore 不参与导入）
├── MODDING.md               模块化与模组开发指南（schema / 动作 / 事件 / 模组 / API）
├── README.md
└── icon.svg                 游戏图标
```

## 测试与验证

```bash
cd han-castle
GODOT="${GODOT_BIN:-godot}"   # 指向你的 Godot 4.8 可执行文件

# 1) 导入资源（首次克隆后建议执行一次）
"$GODOT" --headless --path . --import

# 2) 数据与集成测试（无头）
"$GODOT" --headless --path . --script res://tests/test_logic.gd
"$GODOT" --headless --path . --script res://tests/test_game.gd

# 3) 真实 UI 点击/按键测试（无头或带窗口均可）
"$GODOT" --headless --path . --script res://tests/test_ui_input.gd
"$GODOT" --path . --resolution 1280x720 --script res://tests/test_ui_input.gd

# 4) 截图
"$GODOT" --path . --resolution 1280x720 --script res://tests/capture.gd

# 5) 内容/模组专项校验（管理后台的「Godot 实测校验」用的就是它）
"$GODOT" --headless --path . --script res://tools/validate_content.gd
```

管理后台：无头 Chromium 全流程走查 39 项检查全部通过（含表单↔JSON 同步、保存/撤销/删除、模组新建/编辑/覆盖/删除/启用/复制/删除、合并预览、字段参考、Godot 实测校验、无 JS 异常）；视觉（visuals）表另做 15 项走查（新建/切换 kind/保存/缺贴图报错/删除、示例模组视觉标签页、无 JS 异常）全部通过。走查后 `content/`、`mods/` 与 `user://mods.json` 已恢复原状。

当前结果：`test_logic.gd` 3792 断言全过（含贴图视觉层：single / sheet / atlas、TexturePacker 与 Aseprite 帧表、`user://` 原始 PNG 读取、坏数据丢弃与回退）；`test_game.gd` 173 断言全过（自动试玩两组种子均到第 30 波、674 击杀；示例模组贴图武将 太史慈 在城墙上生成贴图子节点）；`test_ui_input.gd` 57 断言全过（含模组面板启用/停用点击）。`test_logic.gd`、`test_game.gd` 会备份并恢复 `user://save.json`；`test_game.gd`、`test_ui_input.gd`、`capture.gd` 还会备份并恢复 `user://mods.json`。`tests/screenshots/` 带 `.gdignore`，不参与资源导入。

## 设计备注

- **为什么弓弩有射程**：最初版本弓弩手全图索敌，敌人从出生点走到主将的 20 多秒里一直被 6 人集火，导致前 29 波几乎零压力、第 30 波首领突然变成一堵墙。改成「只打进入射程线的敌人」后，敌人在射程内的时间约等于 `232px ÷ 速度`，与塔防曲线模型一致；同时主将的拦截位置、墙上武将的范围技能（张飞 168 半径、诸葛亮只打射程内最密集处）都变得有意义。
- **主将负伤 → 城墙承压**：关羽倒下后，原本围攻他的敌人会走到城墙下砍墙，直到关羽复出把它们重新吸引回去；因此主将生命/武力升级与城防升级、华佗都有用武之地。
- **首领定位**：首领是「围城型」威胁——高血量、慢速、对城墙伤害高，需要玩家把计策与墙上武将的冷却留给它。
- **为什么全面数据驱动**：所有内容（英雄/计策/关卡/货币/公告/事件/敌人/强化）都是 JSON 记录，规则由 `ContentDB` + 7 个业务模块 + `EventEngine` + `ActionRunner` 解释。增删查改只动数据；模组与基础包走同一套叠加与校验流程，坏数据只丢弃单条并报错，不拖垮整局。
- **GDScript 规范**：全部脚本使用 4.x 静态类型（`:=` 仅用于右侧类型明确的表达式、显式标注 `Array[T]`、`call_deferred` 处理首帧聚焦、`Theme`/`theme_type_variation` 统一 UI 样式、程序化 `_draw()` 美术、`Tween` 动画、`SceneTree` 无头测试）。
