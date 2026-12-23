class_name DeployModule
extends RefCounted
## 出阵单位（出阵武将、召唤小兵）的自动索敌与推进范围计算。
##
## 战场沿 x 轴展开：敌军从右侧（spawn_x）向城墙（wall_x）推进。每个出阵单位有两个边界：
##   acquire_x  索敌线：只响应 x <= acquire_x 的敌人，远处的敌人不会让它提前冲锋；
##   max_x      最远推进线：单位最多走到这里，不会一路追到战场最右侧。
## 单位在驻守位 home_x 与 max_x 之间移动；没有可索敌目标时返回 home_x。
## 本模块只做纯计算，不依赖节点树，便于单元测试与在出阵武将 / 小兵之间复用。

## 选取离单位最近的存活敌人（要求 x 在 [min_x, acquire_x] 内）；没有则返回 null。
## enemies 中每个元素需有 position: Vector2、alive: bool；并列时取更靠左（更靠前）的敌人。
static func pick_target(unit_x: float, enemies: Array, acquire_x: float, min_x: float = -INF) -> Variant:
	var best: Variant = null
	var best_d: float = INF
	for e in enemies:
		if e == null or not is_instance_valid(e):
			continue
		if not bool(e.alive):
			continue
		var ex: float = float(e.position.x)
		if ex > acquire_x or ex < min_x:
			continue
		var d: float = absf(ex - unit_x)
		if d < best_d - 0.001:
			best_d = d
			best = e
		elif absf(d - best_d) <= 0.001 and best != null and ex < float(best.position.x):
			best = e
	return best


## 近战出阵单位的理想站位：停在目标左侧 stop_gap 处，并夹在 [home_x, max_x] 之间。
static func melee_desired_x(home_x: float, max_x: float, target_x: float, stop_gap: float) -> float:
	return clampf(target_x - stop_gap, home_x, maxf(home_x, max_x))


## 远程出阵单位的理想站位：与目标保持 preferred_gap，同样不超过最远推进线。
static func ranged_desired_x(home_x: float, max_x: float, target_x: float, preferred_gap: float) -> float:
	return clampf(target_x - preferred_gap, home_x, maxf(home_x, max_x))


## 朝 desired_x 移动一步（不会越过目标），返回新的 x。
static func step_toward_x(x: float, desired_x: float, step: float) -> float:
	return move_toward(x, desired_x, maxf(step, 0.0))


## 敌人停步线：出阵单位站在 unit_x 时，敌人会停在 unit_x + block_offset 处与其交战。
static func block_x(unit_x: float, block_offset: float) -> float:
	return unit_x + block_offset
