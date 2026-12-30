# 汉末.起源 · 模块化与模组开发指南

这份文档说明游戏的数据驱动结构：**所有内容都在 `content/*.json` 里，主代码只负责解释规则**。增删改英雄、计策、关卡、货币、公告、事件、敌人、强化，通常只需要改 JSON，不需要动 `scripts/` 下的任何代码；模组则把同样格式的 JSON 放进独立文件夹即可叠加。

---

## 1. 总览

```
content/*.json  +  mods/<模组>/content/*.json
        │
        ▼
   ContentDB      扫描模组 → 按依赖/优先级叠加 → 深合并/追加/删除 → 校验（坏数据丢弃并报错）→ 生成配置镜像
        │
        ├── CurrencyModule   货币：余额、上限、花费、奖励、格式化
        ├── UpgradeModule    强化：花费曲线、购买、城墙/出阵武将回复
        ├── HeroModule       武将：招募/升级花费、解锁、技能冷却与动作
        ├── SkillModule      计策：按键、冷却、解锁、花费、动作
        ├── EnemyModule      敌人：外观、颜色、波次缩放后的属性
        ├── StageModule      关卡：波次组成、首领轮换、生成时间表、缩放
        └── NoticeModule     公告：标题军情榜、局内 toast / 横幅、文本模板
                │
                ▼
   main.gd / hud.gd / castle_view.gd / enemy.gd   ← 只调用模块 API，不硬编码任何内容
                │  发出 trigger（wave_start、boss_killed、wall_damaged …）
                ▼
   EventEngine    trigger + conditions + actions（once / cooldown / interval / 条件触发）
                │
                ▼
   ActionRunner   声明式动作解释器（伤害、治疗、特效、音效、发货币、设标记、触发事件、刷怪…）
```

- **基础内容包**：`content/`（`pack.json` + 各内容表 + `config.json`）。
- **模组**：`mods/<id>/mod.json` + `mods/<id>/content/*.json`（与基础包同 schema）。内置模组在 `res://mods`，玩家模组放在 `user://mods`（Windows 下通常是 `%APPDATA%\Godot\app_userdata\汉末.起源\mods`）。同 id 时 `user://` 覆盖 `res://`。
- **启用状态**：`user://mods.json`，可在标题界面的「模组管理」面板里开关，切换后立即重载内容与界面。
- **数值与公式**：全部在 JSON 中；`tools/gen_wave_spec.py` 直接读取 `content/` 生成曲线检查用的 `tools/td_spec.json`。

---

## 2. 增删查改速查

| 想做的事 | 改哪里 | 做法 |
| --- | --- | --- |
| 新增英雄 | `content/heroes.json` | 追加一条带 `id` 的记录；界面卡牌、墙上站位、卡面文字自动出现 |
| 改英雄花费 / 冷却 / 技能 | `content/heroes.json` | 改 `recruit_cost` / `upgrade_base` / `upgrade_growth` / `ability` |
| 删除英雄 | `content/heroes.json` | 直接删掉该条，或在模组里写 `{"id": "hua_tuo", "remove": true}` |
| 新增计策 | `content/skills.json` | 追加记录，设置 `key` / `alt_key` / `cooldown` / `unlock` / `actions`；按键映射自动重建 |
| 新增关卡 | `content/levels.json` | 在 `stages` 追加 `{"id", "name", "order", ...}`，缺省字段自动继承 `defaults` |
| 新增货币 | `content/currencies.json` | 追加记录（如 `merit` 军功），花费里写 `{"gold": 520, "merit": 3}` 即可多货币结算 |
| 新增公告 | `content/notices.json` | `placement: "title"` 进标题军情榜；`placement: "play"` 由事件/动作 `show_notice` 触发 |
| 新增事件规则 | `content/events.json` | 写 `trigger` + `conditions` + `actions`，可选 `once` / `cooldown` / `every` |
| 给角色换贴图（可选） | `content/visuals.json` | 按 `visual` 键登记 `single` / `sheet` / `atlas` 贴图，未定义的角色借用内置通用造型（见 4.10） |
| 新增敌人 / 首领 | `content/enemies.json` | 普通敌人加进关卡 `pool`；首领设 `"boss": true` 并加进关卡 `bosses` |
| 新增强化线 | `content/upgrades.json` | 写 `effects`（引用 `config.json → base_stats` 里的属性名） |
| 改数值基线 | `content/config.json` | `base_stats`、`main_hero`、`archers`、`early_call` 等 |
| 新增一种全新效果 | `scripts/core/action_runner.gd` | 加一个 `_op_xxx` 并登记到 `KNOWN_OPS`（只有这种情况才需要改代码） |

改完后建议跑一次测试（见第 9 节）；`tests/test_logic.gd` 会校验所有内容表、模组叠加与事件规则。

> 不想手动改 JSON？第 10 节介绍的 **本地管理后台** 提供图形化增删查改、模组管理、合并预览与 Godot 实测校验。

---

## 3. 通用规则

### 3.1 叠加规则（ContentDB）

- 同一张表按 `id` 索引，顺序表（`hero_order` 等）决定界面显示顺序。
- 记录 `id` 已存在 → **深合并**（对象逐层合并，数组与标量整体替换）。例：`{"id": "archer_dmg", "base_cost": {"gold": 10}}` 只改花费，其余字段保留。
- 记录 `id` 不存在 → **追加**到顺序表末尾。
- `{"id": "xxx", "remove": true}` → **删除**已有记录（关卡在 `stages` 里用同样写法）。
- 模组按 `priority` 从高到低应用；有 `dependencies` 时先应用依赖（拓扑排序）。循环依赖、缺少依赖、依赖未启用 → 该模组 `blocked` 并记录原因。
- 校验失败的单条记录会被丢弃并在 `errors` 中说明原因（带 `[模组id]` 或 `[表名]` 前缀），不会让游戏崩溃；模组管理面板会把这些错误显示在对应模组下方。
- `levels.json` 的 `defaults` 会深合并进每个关卡；关卡里写的字段覆盖默认值（数组整体替换，例如给某关写只含 1 种敌人的 `pool`）。

### 3.2 数值规格

动作参数里的数值可以是普通数字，也可以是带成长的规格对象：

```json
{"base": 70, "per_level": 18, "per_wave": 0, "scale": 1.0, "min": 0, "max": 9999}
```

- `base` 基础值；`per_level` × 武将/技能等级（事件里为 0）；`per_wave` × 当前波次；`scale` 整体倍率；`min` / `max` 夹取。

### 3.3 颜色规格

- `"#rrggbb"` 十六进制；
- 命名色：`accent`（当前武将/计策/事件上下文的主色）、`gold`、`red`、`green`、`white`；
- 对象：`{"color": "accent", "lighten": 0.25, "darken": 0.0, "alpha": 0.85}`。

### 3.4 位置规格（特效 / 范围伤害）

- 关键字：`hero_front`（出阵武将身前）、`hero`、`wall_hero`（施放者站位）、`wall`、`center`、`last_pos` / `last_target`（最近命中点）、`first_target`；
- 坐标：`[x, y]` 或 `{"x": 704, "y": 220}`；
- 许多动作额外支持 `offset` / `from_offset` / `to_offset`：`[dx, dy]`。

### 3.5 文本模板

公告、横幅、飘字里的 `{key}` 会用上下文替换：`{granted_merit}`（本次奖励数量）、`{buff_time:%.0f}`（格式化）、`{wave}`、`{level}`、`{hero_id}` 等；找不到的键替换为空串。

### 3.6 动作的 `if` 条件

每个动作可选 `"if"`：`hit`（本次动作命中过敌人）、`no_hit`、`healed`（本次确实修了城墙）、`hero_alive`、`hero_down`、`always`（默认）。

### 3.7 解锁条件 `unlock`

强化 / 武将 / 计策通用：`{"wave": 4, "flag": "met_liubei", "hero": "zhuge_liang"}`，所有列出的条件同时满足才解锁；省略即始终解锁。

---

## 4. 内容表 schema

### 4.1 `currencies.json` — 货币

```json
{
  "id": "merit", "name": "军功", "glyph": "功", "color": "#e08a5a",
  "start": 0, "cap": 999, "primary": false
}
```

- `start` 开局数量；`cap` 上限（0 = 无上限）；`primary: true` 的货币是主货币（旧的 `state.gold` 读写它、花费写纯数字时默认用它）。未声明 `primary` 时取第一种货币。
- 花费统一写成字典：`{"gold": 240}` 或 `{"gold": 520, "merit": 3}`；`grant_currency` / `spend_currency` 也支持多货币。

### 4.2 `upgrades.json` — 城防强化

```json
{
  "id": "archer_dmg", "name": "强弓", "glyph": "弓", "short": "弓弩手伤害 +5",
  "base_cost": {"gold": 45}, "growth": 1.16, "accent": "#e0b04a",
  "unlock": {"wave": 1},
  "effects": [{"stat": "archer_damage", "add_per_level": 5.0}],
  "heal_on_buy": {"stat": "wall_max_hp", "ratio": 1.0},
  "heal_hero_on_buy": 1.0
}
```

- 花费：`base_cost` 各货币 × `growth ^ 当前等级`（四舍五入）。
- `effects` 每条引用 `config.json → base_stats` 的一个属性，支持 `add_per_level`、`mul_per_level`（每级乘算）、`set`、`min`、`cap`。
- `heal_on_buy`：购买后按「上限增量 × ratio」立即修墙（城防线用）；`heal_hero_on_buy`：按「出阵武将上限增量 × 比例」回复出阵武将（出阵武将强化线用）。
- `max_level` 可选，0/缺省为无上限。

### 4.3 `heroes.json` — 守城武将

```json
{
  "id": "zhang_fei", "name": "张飞", "title": "燕人怒吼", "glyph": "张",
  "visual": "zhang_fei", "role": "attack", "accent": "#d85c4a",
  "desc": "每5秒怒吼，震伤并眩晕近身敌军",
  "recruit_cost": {"gold": 240}, "upgrade_base": {"gold": 110},
  "upgrade_growth": 1.18, "max_level": 0, "unlock": {"wave": 1},
  "ability": {
    "cooldown": 5.0, "requires_hit": true,
    "actions": [ /* 见第 5 节 */ ]
  }
}
```

- 0 级未招募；首次购买花 `recruit_cost` 变为 1 级；之后每级花 `upgrade_base × upgrade_growth ^ (等级 - 1)`。
- `ability.cooldown` 秒自动施放一次；`requires_hit: true` 时只有命中敌人才进入冷却（否则冷却立即回满、下帧重试）；`false` 为定时型（如华佗）。
- `visual` 决定立绘：填内置武将 id（如 `zhang_fei` / `zhao_yun`）即复用其序列帧；**未知值自动使用通用武将造型**（按 `look.robe` 或 `accent` 染色），所以新武将不画图也能直接上场。
- `role`：`attack`（攻击）/ `buff`（增益）/ `summon`（召唤）/ `support`（辅助），缺省 `attack`。用于武将卡上的角色标签，不限制技能类型。
- `look`（可选）：通用造型只读取 `look.robe` 作为染色；需要独立外观请在 `visuals.json` 提供贴图。
- **被动光环武将**：`ability.passive: true` 时 `actions` 可为空，改为提供 `aura` 数组，每条为 `{"stat", "add" / "add_per_level", "mul" / "mul_per_level", "min", "max"}`。光环只在该守城武将登城（在 `state.garrison` 中）时生效，多条同类效果先累加 `add`、再累乘 `mul` 并夹在 `min` / `max` 之间。目前支持的 `stat`：`archer_damage`、`archer_crit_chance`、`hero_cooldown`。
- 守城武将与将位：主城有固定数量的将位（`config.hero_slots.positions`），`state.garrison` 与将位一一对应。城墙上的武将统一称为**守城武将**。招募时自动填入首个空位；将位已满则进入后备，可在武将卡上点击「登城 / 撤下」或点击城墙将位调整。`CastleModule`（`scripts/modules/castle_module.gd`）负责登城、撤下、换位、后备名单与光环汇总，新增守城武将无需手动改坐标。
- 召唤小兵属于**出阵单位**：在 `summon` 动作的 `unit` 中可用 `engage_range`（索敌范围，相对驻守位）、`max_advance`（最远推进距离）、`preferred_gap`（远程单位与目标保持的间距）控制其自动索敌与活动范围，详见第 5 节与 `config.json → main_hero` 的同类字段。

### 4.4 `enemies.json` — 敌人与首领

```json
{
  "id": "huangjin", "name": "黄巾流寇", "visual": "huangjin",
  "hp": 55.0, "speed": 42.0, "armor": 0.0, "bounty": 6,
  "dmg": 12.0, "atk_interval": 1.1, "wall_dmg": 15.0, "spacing": 0.55,
  "radius": 20.0, "scale": 1.0,
  "heal_power": 0.0, "heal_interval": 0.0, "heal_range": 0.0,
  "turban": "#d7a63a", "cloth": "#6f5a45", "accent": "#b8452f"
}
```

- 首领额外写 `"boss": true` 与 `"title": "大贤良师"`。
- `visual` 选择造型：内置 11 种（6 种兵 + 5 种首领）；未知值借用黄巾兵（首领借用华雄）造型，并按 `accent` 染色。
- `spacing` 是同一组敌人依次出场的间隔秒数；`heal_power` / `heal_interval` / `heal_range` 供治疗型敌人使用。
- 波次缩放：`hp`、`bounty`、`dmg`、`wall_dmg` 分别乘 `关卡.scaling.* ^ (波次 - 1)`。

### 4.5 `skills.json` — 计策

```json
{
  "id": "fire", "name": "火攻", "key": "Q", "alt_key": "1",
  "cooldown": 18.0, "unlock": {"wave": 1}, "accent": "#f07a3c",
  "desc": "焚烧最密集的敌群，持续灼烧",
  "cost": {"gold": 0},
  "actions": [ /* 见第 5 节 */ ]
}
```

- `key` / `alt_key` 同时用于键盘映射与按钮文字；新增计策会自动多出一个按钮，右侧面板宽度随数量自适应。
- `cost` 可选，省略即免费；可以是多货币字典。
- 计策需要场上有敌人才能施放（`fire_zone` / `talisman` 等以「最密集敌人」为目标）。

### 4.6 `levels.json` — 关卡与波次

```json
{
  "defaults": {
    "waves": 30, "endless": true, "prep_first": 3.0, "prep": 4.0,
    "clear_bonus": {"currency": "gold", "base": 25, "per_wave": 8},
    "scaling": {"hp": 1.168, "bounty": 1.10, "dmg": 1.075, "wall_dmg": 1.04},
    "wave_enemy_cap": 36, "boss_every": 10,
    "boss_wave_count": {"base": 8, "per_wave": 0.5},
    "normal_wave_count": {"base": 7, "per_wave": 1.1},
    "pool": [
      {"type": "huangjin", "unlock": 1, "weight": 4.0},
      {"type": "liukou", "unlock": 2, "weight": 2.0}
    ],
    "bosses": ["zhang_jiao", "hua_xiong", "lv_bu", "dong_zhuo", "tiangong"]
  },
  "default_stage": "hulao",
  "stages": [
    {"id": "hulao", "name": "虎牢关", "subtitle": "孤城当道", "desc": "…", "order": 1}
  ]
}
```

- 每关字段 = `defaults` 深合并 + 关卡自身字段。
- 波次人数：首领波 `int(boss_wave_count.base + per_wave × 波次)`；普通波 `min(wave_enemy_cap, int(normal_wave_count.base + per_wave × 波次))`。
- 敌人分配：只取 `unlock ≤ 波次` 的池内敌人，按 `weight` 权重取整分配，余数给池中第一个敌种；某个敌种在它的 `unlock` 波至少出现 1 个；首领波在末尾追加 1 个首领。
- 首领轮换：每 `boss_every` 波一次，`(波次 / boss_every - 1) % bosses.size()`；`boss_every: 0` 表示该关没有首领波。
- 新增关卡示例（模组里只需写差异字段）：

```json
{
  "stages": [
    {"id": "chibi", "name": "赤壁", "order": 2, "waves": 15, "boss_every": 5,
     "bosses": ["hua_xiong", "lv_bu"],
     "pool": [{"type": "huangjin", "unlock": 1, "weight": 3.0},
              {"type": "daoshi", "unlock": 2, "weight": 1.0}],
     "scaling": {"hp": 1.12, "bounty": 1.08, "dmg": 1.05, "wall_dmg": 1.03}}
  ]
}
```

### 4.7 `notices.json` — 公告

标题军情榜：

```json
{"id": "title_welcome", "placement": "title", "priority": 10,
 "title": "军情急报", "body": "黄巾四起，董卓乱政。…", "color": "#f0cf7a"}
```

按 `priority` 从高到低显示在标题右侧；无公告时自动隐藏公告板。

局内公告（由事件或动作 `show_notice` 触发）：

```json
{"id": "wall_crisis", "placement": "play", "style": "toast",
 "text": "城墙告急！…", "color": "#ff8a6a", "duration": 2.4, "sound": ""}
```

- `style: "toast"` 在底栏上方显示 `text`，`duration` 秒后淡出；
- `style: "banner"` 在画面中央显示横幅，字段为 `title` / `sub` / `life`；
- `text` / `title` / `sub` 支持 `{key}` 模板；`sound` 可选（音效名如 `coin`、`horn`、`recruit`），`volume_db` 可选。

### 4.8 `events.json` — 事件规则

```json
{
  "id": "mod_boss_merit",
  "trigger": "boss_killed",
  "once": false,
  "cooldown": 0.0,
  "conditions": [ /* 见 6.2 */ ],
  "actions": [ /* 见第 5 节 */ ]
}
```

- `trigger: "interval"` 的周期事件用 `every` 指定间隔秒数（与 `cooldown` 独立）。
- `once: true` 触发一次后记入 `RunState.fired_events`（随存档保存）；`cooldown` 只在本局内计时。
- 规则可被 `fire_event` 动作按 id 直接触发（递归深度上限 4）。

**触发器 `trigger`（共 16 种）**

| trigger | 触发时机 | 常用 payload |
| --- | --- | --- |
| `game_start` | 新开或续玩一局 | `resumed`(bool), `stage` |
| `wave_start` | 一波开始刷怪 | `wave`, `is_boss` |
| `wave_cleared` | 一波清空 | `wave`, `bonus`, `campaign_cleared` |
| `enemy_killed` | 任意敌人被击杀 | `type`, `name`, `bounty`, `kills`, `is_boss`, `wave` |
| `boss_killed` | 首领被击杀（同时也会发 `enemy_killed`） | 同上 |
| `hero_down` / `hero_revived` | 出阵武将倒下 / 复活 | `wave` |
| `skill_cast` | 施放计策 | `id`, `wave` |
| `upgrade_bought` | 购买强化 | `id`, `level`, `wave` |
| `hero_bought` | 招募或升级武将 | `id`, `recruited`, `level`, `wave` |
| `wall_damaged` | 城墙受损 | `amount`, `ratio`, `wave` |
| `early_call` | 提前迎战 | `bonus`, `wave` |
| `game_over` | 城破 | `wave`, `kills` |
| `currency_changed` | 货币增减 | `id`, `delta`, `balance`, `reason` |
| `flag_set` | `set_flag` 设置标记 | `key`, `value` |
| `interval` | 每 `every` 秒 | `interval: true` |

**条件 `conditions`**（数组，全部满足；也可以写单个对象；每条可加 `"negate": true` 取反）

| type | 字段 | 说明 |
| --- | --- | --- |
| `wave` | `eq/ne/gte/gt/lte/lt` | 波次（默认取 payload.wave，否则 state.wave） |
| `flag` | `key`, `value`（默认 true） | 标记值 |
| `currency` | `id`（默认主货币）, 比较字段 | 当前余额 |
| `wall_ratio` | `below`, `above`, 比较字段 | 城墙血量比例（`below` 为严格小于，`above` 为严格大于） |
| `kills` | 比较字段 | 累计击杀 |
| `run_time` | 比较字段 | 本局已进行秒数 |
| `upgrade_level` | `id`, 比较字段 | 某强化等级 |
| `hero_level` | `id`（`"main"` 为出阵武将强化）, 比较字段 | 某守城武将等级 |
| `chance` | `p`（0~1） | 概率判定 |
| `payload` | `key` + `eq/ne/in/truthy` | 事件负载字段 |
| `stage` | `id` | 当前关卡 id |

比较字段：`eq`、`ne`、`gte`、`gt`、`lte`、`lt`。

### 4.9 `config.json` — 布局与基础数值

- `layout`：`view_w`、`view_h`、`hud_top_h`、`panel_top_y`、`ground_y`、`wall_x`、`wall_top_y`、`hero_x`、`spawn_x`（同时驱动背景、城墙、站位与 HUD 底栏高度）。
- `main_hero`：出阵武将（关羽）的 `name`、`glyph`、`revive_time`、`cleave_targets`、`pierce`、`reach`、`block_offset`、`attack_from_x`，以及自动索敌与推进范围：`move_speed`（移动速度）、`max_advance`（最远推进距离，最远推进线 = `layout.hero_x + max_advance`）、`engage_range`（索敌范围，索敌线 = `layout.hero_x + engage_range`）。出阵武将与召唤小兵共用 `DeployModule`（`scripts/modules/deploy_module.gd`）的索敌与站位计算：在驻守位 `home_x` 与最远推进线 `max_x` 之间移动，只响应索敌线内的敌人，没有目标时回到驻守位。
- `archers`：`count`、`range_x`、`spots`（弓手站位；数量与站位不一致时自动按 `count` 均分）。
- `hero_slots.positions`：城墙将位坐标数组 `[[x, y], ...]`，下标即 `state.garrison` 的槽位下标（基础内容为 15 个：上排 8 个 y=342，下排 7 个 y=448 并绕开城门拱洞）。省略时回退为同样的两层木台 15 个默认将位。
- `base_stats`：所有强化的基础属性（`wall_max_hp`、`archer_damage`、`archer_interval`、`archer_crit_chance`、`archer_crit_mult`、`archer_pierce`、`hero_max_hp`、`hero_damage`、`hero_interval`）。新增强化只能引用这里已有的属性名。
- `early_call`：`base` + `per_second` × 剩余备战秒数。

### 4.10 `visuals.json` — 贴图视觉层（可选）

内置角色使用 `content/visuals.json` 中的序列帧（由 `tools/build_kaykit.py` 生成）。模组可以用同样的格式新增或覆盖任意 `visual`，`id` 必须等于武将 / 敌人的 `visual` 字段值：

| 字段 | 说明 |
| --- | --- |
| `id` | 视觉键：对应 `heroes.json` / `enemies.json` 的 `visual`，或 `config.json → main_hero.visual` |
| `kind` | `single`（单图）/ `sheet`（网格序列帧）/ `atlas`（图集帧表） |
| `texture` | `res://` 或 `user://` 图片路径（PNG / WebP / JPG 均可；`user://` 下未导入的图片也能直接读取） |
| `filter` | `linear`（默认，手绘 / 高清）或 `nearest`（像素画） |
| `anchor` | 归一化锚点 `[x, y]`，默认 `[0.5, 1.0]`（贴图底边中点 = 角色脚底） |
| `offset` | 锚点额外像素偏移 `[x, y]`，默认 `[0, 0]` |
| `scale` | 缩放，数字或 `[x, y]`，默认 `1` |
| `frame` | 仅 `sheet`：单帧尺寸 `{"w": 32, "h": 44}` |
| `frames` | 仅 `atlas`：帧区域表，支持 `{帧名: {x, y, w, h}}`、TexturePacker JSON Hash 的 `{帧名: {frame: {x, y, w, h}}}`、Aseprite 导出的数组 `[{filename, frame: {x, y, w, h}}]` |
| `anim` | 动画表：`sheet` 写 `{动画名: {row, frames, fps}}`（可选 `col` 指定起始列）；`atlas` 写 `{动画名: {frames: [帧名…], fps}}`（也可直接写帧名数组，fps 默认 8） |

示例（`mods/example_mod/content/visuals.json`）：

```json
[
  {
    "id": "taishi_ci",
    "kind": "sheet",
    "texture": "res://mods/example_mod/sprites/taishi_ci.png",
    "frame": {"w": 32, "h": 44},
    "anim": {
      "idle": {"row": 0, "frames": 2, "fps": 2.5},
      "attack": {"row": 1, "frames": 2, "fps": 8}
    },
    "anchor": [0.5, 1.0], "offset": [0, 0], "scale": 2.0, "filter": "nearest"
  }
]
```

- **动画名**：`idle`（待机）、`walk`（行走，敌人 / 出阵武将）、`attack`（攻击，敌人 / 出阵武将）、`down`（负伤，仅出阵武将）。缺失时自动回退：`attack → walk → idle`、`walk → idle`、`down → idle`。
- **接入范围**：敌人（`enemy.gd`：按移动 / 攻击状态切 `walk` / `attack` / `idle`，叠加受击闪白与死亡补间）、守城武将（`castle_view.gd`：`idle` 帧动画，每个贴图武将使用独立子节点以支持 `nearest`）、出阵武将（`hero_unit.gd`：`idle` / `walk` / `attack` / `down`）。首领、召唤小兵与弓弩手同样使用序列帧。
- **回退**：`visuals.json` 没有对应记录、贴图文件不存在或记录校验失败（`ContentDB` 报错并丢弃该条）时，使用内置通用造型，不会崩溃。
- **模组**：模组可自带 `sprites/` 目录并在自己的 `content/visuals.json` 中新增或覆盖任意 `visual`（同 `id` 深合并，`{"id": "...", "remove": true}` 可移除）。内置模组路径写 `res://mods/<id>/sprites/…`，用户模组写 `user://mods/<id>/sprites/…`。
- **像素画**：把 `filter` 设为 `nearest`（只作用于该贴图节点，不影响其他角色与字体）；`scale` 用整数倍（如 `2.0`）保持像素清晰。
- **导出提示**：Aseprite 可用 `aseprite -b hero.aseprite --sheet hero.png --data hero.json` 导出图集 + 帧表，把 JSON 的 `frames` 与帧名填进 `atlas` 记录即可；TexturePacker 的 JSON Hash `frames` 可直接粘贴。示例素材由 `python tools/gen_demo_sprites.py` 生成（纯标准库写 PNG，2×2 帧：上排 idle、下排 attack）。

---

## 5. 动作 `actions`（ActionRunner）

所有动作都是 `{"op": "...", ...参数, "if": "..."}`；未知 `op` 或引用不存在的公告/货币/事件会被内容校验拦截。

| 类别 | op | 主要参数 |
| --- | --- | --- |
| 伤害 | `damage_area` | `center`, `radius`, `damage`, `pierce`, `stun`, `source` |
| | `stun_area` | `center`, `radius`, `stun` |
| | `damage_all` | `damage`, `pierce`, `stun`, `source` |
| | `damage_front` | `damage`, `pierce`, `source`（最前的单个敌人） |
| | `damage_chain` | `band`, `max_targets`, `x_tolerance`, `damage`, `pierce`, `source`（沿一列贯穿） |
| | `talisman` | `target`(densest/front), `radius`, `damage`, `pierce`, `burn_dps`, `burn_time`, `source`, `sound`, `volume_db`, `pitch`, `text`, `impact_color`, `impact_sound` |
| | `fire_zone` | `target`, `radius`, `max_x`, `offset`, `duration`, `total`, `pierce`, `burn_ratio`, `burn_time`, `tick_interval` |
| | `arrow_volley` | `count`, `range_x`, `damage`, `pierce`, `from`, `from_offset`, `source`, `sound`, `volume_db`, `pitch`（对射程内最前的 `count` 个敌人各射一箭，箭矢追踪命中） |
| | `chain_lightning` | `targets`, `jump_radius`, `damage`, `pierce`, `falloff`, `stun`, `color`, `width`, `life`, `from`, `from_offset`, `source`（从最前敌人起在附近敌人间跳跃，每跳伤害乘 `falloff`，命中可附带眩晕） |
| | `arcane_burst` | `target`(densest/front), `radius`, `max_x`, `offset`, `damage`, `pierce`, `slow`, `slow_time`, `source`（范围伤害并施加减速，减速同时降低移动与攻击频率） |
| 召唤 | `summon` | `count`, `from`, `unit`：`kind`(melee/ranged), `name`, `glyph`, `color`, `hp`, `damage`, `interval`, `speed`, `duration`, `reach`, `scale`, `max_active`, `hold_offset`, `range_x`, `pierce`, `engage_range`, `max_advance`, `preferred_gap`（数值支持 `{base, per_level}` 成长；小兵为出阵单位，驻守位 `wall_x + 16 + hold_offset`，只索敌 `home_x + engage_range` 内的敌人并最多推进 `max_advance`，近战停在目标左侧交战、远程在 `range_x` 内放箭，受 `duration` 与 `max_active` 限制） |
| 治疗 | `heal_wall` | `flat`, `ratio`（× 城墙上限） |
| | `heal_hero` | `flat`, `percent`（× 出阵武将上限） |
| 增益 | `buff` | `kind: "arrow_rain"`：`time`, `rate`, `extra_interval`, `extra_start`；`kind: "drum"`：`time`, `dmg_mult`, `speed_mult`；`kind: "rally"`：`time`, `dmg_mult`, `speed_mult`（全军伤害与攻速增益）；`kind: "haste"`：`time`, `speed_mult`, `cd_mult`（攻速提升并缩短武将技能冷却）。`rally` / `haste` 与战鼓、箭雨彼此叠乘 |
| 特效 | `fx_ring` | `pos`, `offset`, `r0`, `r1`, `color`, `life`, `width` |
| | `fx_streak` | `from`, `from_offset`, `to`, `to_offset`, `color`, `width`, `life` |
| | `fx_text` | `pos`, `offset`, `text`, `color`, `size`, `life`, `rise`, `gravity`, `serif` |
| | `fx_burst` | `pos`, `color`, `count`, `speed`, `life`, `size`, `gravity`, `kind`(spark/smoke) |
| | `fx_banner` | `title`, `sub`, `color`, `life` |
| | `fx_boulders` | `count`, `radius`, `radius_per_target`, `delay` |
| 反馈 | `sound` | `name`, `volume_db`, `pitch`（数字或 `[min, max]` 随机区间） |
| | `trauma` | `amount`（镜头震动） |
| | `toast` | `text`, `color` |
| | `show_notice` | `id`（播放 `notices.json` 里 `placement: "play"` 的公告） |
| 经济 | `grant_currency` | `currency`（默认主货币）, `amount`, `reason`；写入 `ctx.granted_<币种>` |
| | `spend_currency` | `currency`, `amount`, `reason`（余额不足则不扣） |
| 流程 | `set_flag` | `key`, `value`（默认 true；会发出 `flag_set` 触发） |
| | `clear_flag` | `key` |
| | `fire_event` | `id`, `payload`（直接触发某条事件规则） |
| | `grant_upgrade` | `id`, `levels`（默认 1） |
| | `grant_hero` | `id`, `levels`（默认 1） |
| | `spawn_enemy` | `type`, `count`（默认 1） |

可用音效名见 `tools/gen_assets.py` 的 `build_audio()`：`click`、`error`、`buy`、`recruit`、`coin`、`heal`、`bow`、`hit`、`crit`、`die`、`wall_hit`、`spear`、`snipe`、`shout`、`horn`、`boss`、`fire`、`rock`、`drum`、`gameover`。

---

## 6. 模组（Mod）

### 6.1 目录结构

```
mods/example_mod/
├── mod.json
├── sprites/
│   └── taishi_ci.png        贴图素材（可选，2×2 像素序列帧）
└── content/
    ├── currencies.json
    ├── heroes.json
    ├── events.json
    ├── notices.json
    └── visuals.json         贴图视觉定义（可选，把 taishi_ci 换成贴图）
```

`mod.json` 字段：

| 字段 | 必填 | 说明 |
| --- | --- | --- |
| `id` | 是 | 唯一标识（缺省用文件夹名）；启用状态、错误归属都按它记录 |
| `name` | 是 | 显示名称 |
| `version` | 建议 | 版本号 |
| `author` / `description` | 否 | 模组面板显示 |
| `priority` | 否 | 数字越大越晚应用（覆盖其他模组），默认 0 |
| `enabled_by_default` | 否 | 缺省 true；示例模组为 false（需手动启用） |
| `dependencies` | 否 | 依赖的模组 id 数组；依赖未启用或缺失则无法启用 |
| `game_version` | 否 | 仅作说明，当前不拦截 |

### 6.2 安装玩家模组

1. 把模组文件夹放进 `user://mods/`（Windows：`%APPDATA%\Godot\app_userdata\汉末.起源\mods\<文件夹>\`，里面直接是 `mod.json` 与 `content/`）；
2. 打开游戏标题界面 →「模组管理」→ 点该模组右侧「启用」；
3. 内容立即重载（HUD 的货币栏、强化/武将卡、计策按钮、标题军情榜都会按新内容重建），下次启动保持启用。

如果模组有坏数据或依赖问题，面板会在该行与底部列出具体错误，其余内容照常运行。

### 6.3 内置示例模组 `mods/example_mod`（军功犒赏）

- 新增货币 `merit` 军功（上限 999，显示在顶栏铜钱右侧）；
- 新增武将 `taishi_ci` 太史慈（招募花费 `520 铜钱 + 3 军功`，`visual: "taishi_ci"` 使用模组自带贴图）；
- 新增事件：开局提示 `mod_intro`、首领击杀 `mod_boss_merit`（军功 +2 并显示 `斩将获军功 +{granted_merit}`）、周期补给 `mod_supply_drop`（`interval` 30 秒，第 5 波后 50% 概率军功 +1）；
- 新增 4 条公告（3 条局内 toast + 1 条标题军情榜，优先级 4）。

它是「不改主代码扩展内容」的完整参考：新货币、新武将、多货币花费、事件周期触发、模板文本、标题公告一次演示完。

### 6.4 模组能力边界

- 可以：新增/覆盖/删除任何内容表记录、新增关卡、改写事件规则、用声明式动作组合新技能、用 `config.json` 覆盖布局与基础数值（深合并）。
- 需要改代码：全新的动作类型（在 `ActionRunner` 加 `_op_*` 并登记 `KNOWN_OPS`）、全新的触发器（`EventEngine.KNOWN_TRIGGERS` + `main.gd` 里 `emit_event`）、全新的条件类型（`EventEngine.KNOWN_CONDITIONS` + `_eval_condition`）、全新的内置角色造型（`tools/kaykit/units.gd`，模组直接提供贴图即可，无需改代码）。

---

## 7. 运行时模块 API（写代码时用）

`main.gd` 持有 `db` 与全部模块，HUD 与视图通过它们取数据：

- `ContentDB`：`order` 表（`hero_order` 等）、`*_def(id)`、`unlock_ok(unlock, state)`、`unlock_label`、`compute_stats(upgrades)`、`color_of`、`mod_reports`、`errors`。
- `CurrencyModule`：`primary_id()`、`name_of`、`normalize(cost)`、`can_afford`、`spend`、`grant`、`grant_all`、`format_cost`、`shortage_message`。
- `UpgradeModule`：`order()`、`cost(state, id)`、`can_buy`、`buy`（返回 `{ok, cost, level, wall_healed, hero_max_gained}`）、`is_unlocked`、`unlock_text`、`stats`。
- `HeroModule`：`order()`、`cost`、`can_buy`、`buy`（`{ok, recruited, level, cost}`）、`cooldown`、`requires_hit`、`actions`、`max_level`。
- `SkillModule`：`order()`、`cooldown`、`is_unlocked`、`unlock_wave`、`cost`、`can_afford`、`actions`、`keys_of`、`id_for_key`、`accent`。
- `EnemyModule`：`order()`、`boss_order()`、`def`、`is_boss`、`visual_of`、`colors_of`、`scaled_stats(type_id, wave, scaling)`。
- `StageModule`：`default_stage_id()`、`def(stage_id)`、`waves_total`、`prep_first/prep_time`、`wave_is_boss`、`boss_for_wave`、`wave_clear_bonus`、`wave_composition`、`wave_preview_text`、`wave_total_enemies`、`spawn_schedule`、`enemy_scaled_stats`。
- `NoticeModule`：`title_notices()`、`play(id, world, ctx)`、`format_text`。
- `EventEngine`：`bind(state)`、`emit(trigger, payload)`、`fire(id, payload)`、`tick(dt)`、`check_conditions`、`cooldown_left`。
- `ActionRunner`：`run(actions, ctx)`；`val` / `resolve_color` / `resolve_pos` / `_format_text` 等工具。
- 内容热重载：`main.reload_content()`（等价于在模组面板点启用/停用）。

---

## 8. 存档与事件状态

存档版本 2（`user://save.json`）：

```json
{
  "version": 2, "best_wave": 6,
  "run": {
    "stage_id": "hulao", "wave": 7, "castle_hp": 700.0,
    "currencies": {"gold": 123, "merit": 2},
    "total_earned": {"gold": 4321, "merit": 5},
    "upgrades": {"archer_dmg": 2}, "heroes": {"zhang_fei": 1},
    "kills": 42, "flags": {}, "fired_events": {"opening_notice": true},
    "seen_notices": {"opening": true}, "run_time": 77.5
  }
}
```

- `once` 事件与公告记忆随存档保存；读档时只保留当前内容里仍存在的货币/强化/武将。
- 版本 1 旧档（单一 `gold` 字段、整数 `total_earned`）读取时自动迁移为 v2；更高版本拒绝读取并回退 `.bak`。
- 新增/删除模组后读旧档不会崩溃：未知字段被忽略，缺失字段取默认值（例如模组货币被停用后，该货币不再显示也不再可用）。

---

## 9. 改完内容后怎么验证

```bash
cd End-of-the-Han-Dynasty
GODOT="${GODOT_BIN:-godot}"   # 指向你的 Godot 4.8 可执行文件

# 首次克隆后建议先导入一次资源：
"$GODOT" --headless --path . --import

"$GODOT" --headless --path . --script res://tests/test_logic.gd    # 内容校验 / 模组叠加 / 事件 / 存档
"$GODOT" --headless --path . --script res://tests/test_game.gd     # 真实场景 + 示例模组 + 自动试玩
"$GODOT" --headless --path . --script res://tests/test_ui_input.gd # 合成鼠标/键盘驱动 UI（含模组面板）
"$GODOT" --path . --script res://tests/capture.gd                  # 重新截图到 tests/screenshots/

# 改动了波次/敌人/缩放数值时，重新生成曲线检查输入：
python tools/gen_wave_spec.py    # 输出 tools/td_spec.json，可交给外部曲线检查脚本

# 新增中文文本后重新子集化字体（会扫描 scripts/、content/、mods/；
# 需先将 CEF Fonts CJK 原字体放到 tools/font_sources/，详见 assets/fonts/NOTICE.md）：
python tools/gen_assets.py

# 只做内容/模组校验（无头 Godot 真实加载 ContentDB，输出 VALIDATE_JSON 行）：
"$GODOT" --headless --path . --script res://tools/validate_content.gd
```

---

## 10. 图形化管理后台（`tools/admin`）

一个只依赖 Python 标准库的本地 Web 管理后台：**双击 `tools/admin/启动管理后台.bat`**（或运行 `python tools/admin/server.py`），脚本会自动在 `http://127.0.0.1:8765/` 启动服务并打开浏览器（端口被占用时自动顺延，可用 `--port 9000 --no-open` 指定）。修改直接写入磁盘上的 `content/*.json`、`mods/*/` 与 `user://mods.json`，刷新即可看到结果；关掉命令行窗口即停止服务。

### 10.1 功能一览

| 页面 | 能做什么 |
| --- | --- |
| 概览 | 各内容表记录数、基础内容包信息、模组启用状态、校验结果、当前生效内容包顺序、所有路径一览 |
| 基础内容（货币/强化/武将/敌人/计策/公告/事件/视觉） | 左侧列表 + 搜索；**结构化表单**与**完整 JSON** 双模式双向同步；新建 / 保存 / 撤销 / 删除；列表上直接标出「被模组覆盖 / 未生效」 |
| 关卡 | `defaults`（波数、无尽、成长系数、清场奖励、首领间隔、波次池、首领轮换…）、`default_stage`、`stages` 增删改；单关可覆盖默认字段（留空即继承） |
| 配置 / 内容包 | `config.json`（布局、出阵武将、弓手、`base_stats`、提前迎战…）与 `pack.json` 的通用对象表单（数字/文本/布尔/数组 JSON），支持新增/删除任意字段 |
| 模组管理 | 新建（内置 `mods/` 或用户 `user://mods`，可选依赖模组）、启停开关（写 `user://mods.json`）、复制、删除（带确认） |
| 模组内容编辑 | `mod.json` 清单编辑；各内容表与关卡/配置分标签页编辑；**新建记录**（new）、**覆盖基础条目**（选一条基础记录复制进模组，自动标为 patch）、**删除基础条目**（`{"id", "remove": true}`）、删除模组内容文件；列表标注 新增/覆盖/删除 |
| 合并预览 | 模拟 ContentDB：加载顺序、每张表合并后的最终记录与来源徽章、点击行展开完整 JSON、`levels.defaults` 已并入各关；列出合并错误/警告 |
| 字段参考 | 从 `action_runner.gd` / `event_engine.gd` / `gen_assets.py` 源码解析的 op 列表与字段、触发器、条件类型与比较字段、音效名、命名颜色、位置、当前可引用 ID |
| 校验中心 | Python 即时校验（每次保存后刷新，规则与 ContentDB 一致）+ **Godot 实测校验** 按钮（调用 `tools/validate_content.gd`，无头 Godot 真实加载并返回 errors/warnings/packs/reports/counts） |

### 10.2 结构化编辑器支持的特殊控件

- **花费 `cost`**：`{货币id: 数量}` 行编辑，货币下拉来自合并后的货币表（含模组货币）。
- **动作 `actions`**：每个动作卡片选择 `op` 后自动切换为该动作专属字段（位置/偏移、数值或成长公式、颜色对象、音效、`if` 条件…）；可上移、下移、复制、删除；未知附加字段会提示并在 JSON 中保留。
- **成长公式 `numspec`**：数字 ↔ `{base, per_level, per_wave, scale, min, max}` 一键切换。
- **颜色**：命名色（`accent/gold/red/green/white`）、`#hex` 取色器、对象 `{color, alpha, lighten, darken}` 一键切换。
- **位置**：预设位置（`hero_front/hero/wall/center/last_pos/…`）或自定义坐标 `{x, y}`。
- **条件 `conditions`**：按 `type` 显示可用字段（`wave/kills/run_time` 比较、`flag`、`currency`、`wall_ratio`、`upgrade_level`、`hero_level`、`chance`、`payload`、`stage`），支持 `negate` 取反。
- **效果 `effects`**：属性下拉（来自 `config.base_stats`）+ `add_per_level / mul_per_level / set / min / max / cap`。
- **公告**：`placement=title` 与 `placement=play`（`toast` / `banner`）字段随选项切换；`sound` 下拉来自音效名解析。
- **视觉 `visuals`**：`kind` 切换显示单帧尺寸 `frame` + 动画表 `anim`（sheet）或帧区域表 `frames` + 动画表 `anim`（atlas）；`anchor` / `offset` 用向量输入；校验会检查贴图文件是否存在、帧名是否齐全。
- **解锁 `unlock`**：`wave / flag / hero` 任填；**依赖模组**：chips + 下拉添加。
- **JSON 面板**：任何记录/文件都可直接编辑完整 JSON，点「应用 JSON 到表单」即回填表单；保存时若 JSON 框有未应用的修改会自动先解析应用（解析失败会阻止保存并报错）。

### 10.3 后台接口（供脚本/二次开发）

`server.py` 是单文件 `ThreadingHTTPServer`，仅监听 `127.0.0.1`，静态前端在 `tools/admin/web/`（`index.html` + `app.js` + `style.css`）：

| 方法与路径 | 说明 |
| --- | --- |
| `GET /api/overview` | 路径、Godot 位置、基础计数、模组列表（含 enabled/blocked/errors/记录数）、校验摘要 |
| `GET /api/content` | 读取 `content/*.json` 全部文件（`{files, errors}`） |
| `GET /api/merged` | 合并后的最终内容（`packs/reports/errors/warnings/tables/levels/config`） |
| `GET /api/reference` | ops/triggers/conditions/audio/colors/positions 与可引用 ID |
| `GET /api/mod/<source>/<id>` | 模组清单、内容文件、解析错误、每条记录的类型（new/patch/remove） |
| `PUT /api/content/<file>` | 整文件覆盖保存基础内容（校验顶层形状：表为数组，`pack/config/levels` 为对象） |
| `PUT /api/mod/<source>/<id>/<manifest\|levels\|config\|TABLE>` | 保存模组清单或内容文件（`manifest.id` 不可改） |
| `DELETE /api/mod/<source>/<id>/<levels\|config\|TABLE>` | 删除模组内容文件 |
| `POST /api/mods/create` | 新建模组（`{source,id,name,version,author,description,priority,enabled_by_default,dependencies}`，id 规则 `^[a-z0-9_]{2,40}$`） |
| `POST /api/mods/toggle` | 启用/停用（`{source,id,enabled}` → 写 `user://mods.json`） |
| `POST /api/mods/duplicate` | 复制模组（`{source,id,new_id,new_name}`，自动去掉对新 id 自身的依赖） |
| `POST /api/mods/delete` | 删除模组目录（校验目标在模组根目录内）并清理启用记录 |
| `POST /api/validate` | 运行无头 Godot `tools/validate_content.gd`，返回 `{ok, errors, warnings, packs, reports, counts, godot}` |

写文件均为「先写 `.tmp` 再原子替换」，UTF-8 不转义中文、2 空格缩进，与手工编辑格式一致。

### 10.4 后台自身验证

- 已用无头 Chromium 对后台做过全流程走查（39 项检查全部通过）：概览渲染、表单↔JSON 同步、保存/撤销/删除、公告字段切换、事件条件与动作卡片、关卡增删、配置与内容包表单、新建模组 → 编辑 manifest → 新建/覆盖/删除记录 → 删除内容文件 → 启用 → 复制 → 删除、合并预览展开、字段参考、Godot 实测校验，以及全程无 JS 异常。走查前备份 `content/`、`mods/` 与 `user://mods.json`，结束后恢复。
- 视觉（`visuals`）表另做 15 项走查（新建 → 切换 sheet → 保存 → 缺贴图报错 → 删除、示例模组视觉标签页、无 JS 异常）全部通过。

`test_logic.gd` 会打印所有校验错误；若某条内容被丢弃，先看 `RESULT` 上方的 `FAIL:` 行或运行游戏打开「模组管理」查看错误列表。

---

## 宝物 `relics.json`

首领波击退后从中随机抽三件供玩家选择。模组可在自己的 `content/relics.json` 新增、覆盖或移除（规则同其他内容表）。

```json
{"id": "yuxi", "name": "传国玉玺", "glyph": "玺", "accent": "#ffd45e", "desc": "击杀与过关所得铜钱增加 20%",
 "max_stacks": 3, "effects": [{"stat": "gold_mult", "add_per_level": 0.2}]}
```

`effects` 与强化的写法相同（`add_per_level` / `mul_per_level` / `cap` / `min`，按持有层数计算），`stat` 必须是 `config.json → base_stats` 中的键；除原有属性外还可用 `gold_mult`、`damage_mult`、`team_speed_mult`、`skill_cd_mult`、`revive_mult`、`wall_regen`（每秒修复城墙上限的比例）和 `clear_income`。内容管理后台暂未提供宝物表的编辑界面，请直接编辑 JSON。
