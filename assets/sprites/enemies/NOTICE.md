# 敌人贴图说明

`assets/sprites/enemies/` 下的六张序列帧（`cleric`、`monk`、`ranger`、`rogue`、`warrior`、`wizard`）
由 **Quaternius RPG Characters** 资源包中的 3D 模型预渲染生成，每个角色包含待机、行走、攻击与倒地死亡四组动作。

- 资源包：Quaternius · RPG Characters（Nov 2020）
- 作者：Quaternius（<https://quaternius.com>）
- 来源：<https://quaternius.com/packs/rpgcharacters.html>
- 许可证：CC0 1.0 Universal（公共领域贡献，可自由用于个人与商业项目）

重新生成步骤：

1. 将资源包 `glTF/` 目录中的 `Cleric.gltf`、`Monk.gltf`、`Ranger.gltf`、`Rogue.gltf`、`Warrior.gltf`、`Wizard.gltf` 放入 `tools/quaternius_rpg/`（该目录已被 git 忽略）。
2. 运行 `godot --path . --import` 导入模型。
3. 运行 `godot --path . --script res://tools/render_enemy_sprites.gd` 渲染各动作帧到 `tools/quaternius_rpg/frames/`。
4. 运行 `python tools/build_enemy_sheets.py` 裁切、拼合并输出到 `assets/sprites/enemies/`。
