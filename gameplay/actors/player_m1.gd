extends CharacterBody3D
## 玩家：移动、闪避、自动攻击、6 个主技能、被动/装备、受击结算。角色（铁卫/元素术士）由 character_id 决定。
const CastModifiers = preload("res://gameplay/actors/cast_modifiers.gd")
const CombatFeedback = preload("res://presentation/combat_feedback.gd")
## 数值规则在 CharacterStats / 各 Skill 里，这里只负责输入、场景交互和表现。
## 联机（M2）按 control 分四种：
## - LOCAL     单人或主机本地玩家：读键盘，完整结算
## - REMOTE    主机上的远程玩家：读网络输入（net_*），完整结算；掉线时 ai_controlled 由机器人代打
## - PREDICTED 客户端自己的角色：读键盘本地预测移动，不结算战斗，位置由主机校正
## - PUPPET    客户端上的其他玩家：只插值显示主机快照

signal died(reason: String)
signal revived
## 客户端预测闪避时发出，NetSession 转发给主机。
signal dodge_requested
signal equipment_added(item_id: String)
## 重复拾取：品质提升或传说强化
signal equipment_upgraded(item_id: String)
## 实际扣血后发出（HUD 受伤闪红、飘字）。
signal hurt(amount: float)

enum ControlMode { LOCAL, REMOTE, PREDICTED, PUPPET }

const SPEED: float = 8.0
const DODGE_SPEED: float = 26.0
const DODGE_TIME: float = 0.18
const CHARGE_TIME: float = 0.2
const ARENA_HALF: float = 97.0
const FLAME_CORE_BURN_DPS: float = 12.0
## 技能栏：输入动作 -> 技能 id（顺序与角色的 skills 列表一致）
const SKILL_ACTIONS: Array[String] = ["skill_0", "skill_1", "skill_2", "skill_3", "skill_4", "skill_5"]
const SLOT_COLORS: Array[Color] = [Color(0.2, 0.6, 1.0), Color(1.0, 0.6, 0.15), Color(0.7, 0.35, 1.0), Color(0.3, 0.9, 0.5)]
const REVIVE_HEALTH_RATIO: float = 0.3

@export var max_health: float = 1000.0
@export var attack_damage: float = 25.0
@export var attack_range: float = 3.5
@export var attack_interval: float = 1.0
## 自动施放：技能冷却好且附近有敌人时自动释放（T 键切换）。
@export var auto_cast: bool = false
var _auto_delay := 0.0

## 角色 id（CharacterCatalog）。远程/傀儡玩家在加入场景树前设置；
## 留空时（场景里的本地玩家）在 _ready 读 NetConfig.character_id——子节点 _ready 早于游戏场景，场景来不及设置。
var character_id: String = ""
var move_speed: float = SPEED
## "pulse" 自身周围范围脉冲（铁卫），"bolt" 射击最近的敌人（元素术士/牧师），"slash" 近身斩击（影行者）
var attack_kind: String = "pulse"
## 暴击率（影行者），自动攻击和技能共用，暴击 2 倍伤害。
var crit_chance: float = 0.0
var _bolt_color: Color = Color(0.6, 0.75, 1.0, 0.8)
## 远程普攻的飞行物外观（SkillVfx.missile 的 kind）：元素术士 crystal，牧师 holy
var _bolt_fx: String = "crystal"
## 治疗与护盾倍率（天赋）
var heal_mult: float = 1.0
## 天赋等级 {天赋 id: 等级}。本地玩家在 _ready 读存档；主机上的远程玩家由 NetSession 在加入场景树前写入。
var talent_ranks: Dictionary = {}
var _talents_set: bool = false
var entity_id: int = 0
var attack_timer: float = 0.0
var stats: CharacterStats = null
var ability_system: AbilitySystem = null
var shield_bash: ShieldBash = null
var status: StatusEffects = StatusEffects.new()
var facing: Vector3 = Vector3.FORWARD
## 模拟/AI 用：非零时代替键盘输入作为移动方向。
var move_override: Vector3 = Vector3.ZERO
var dodge_cooldown_remaining: float = 0.0
var last_damage_source: String = ""
## 来源 -> 累计承受伤害（结算界面和模拟用）
var damage_taken_by_source: Dictionary = {}
var is_dead: bool = false
## 联机：槽位（0 = 主机）、控制方式、显示名
var net_slot: int = 0
var control: ControlMode = ControlMode.LOCAL
var display_name: String = "铁卫"
## REMOTE：最近一次网络输入（移动方向、朝向、已处理序号）
var net_move: Vector3 = Vector3.ZERO
## 主机：远程玩家排队中的输入 [序号, 移动, 朝向, 瞄准点, 鼠标瞄准中]（见 apply_net_input）
var _net_inputs: Array = []
const NET_INPUT_MAX_BACKLOG: int = 4
## 客户端：主机同步来的移速总倍率（减速 × 属性 × 战吼），预测移动用
var net_speed_mult: float = 1.0
## 主机：当前移速总倍率（发给客户端）。
func speed_mult() -> float:
	return status.speed_multiplier() * stats.move_speed_multiplier()
var net_facing: Vector3 = Vector3.FORWARD
var net_input_seq: int = 0
## 掉线托管 / --bot：由 PlayerBot 驱动 move_override 并自动施放
var ai_controlled: bool = false
var bot: PlayerBot = null
## 倒地后被队友救起的进度（0-1），由游戏场景的救援逻辑写入
var revive_progress: float = 0.0
## PUPPET / PREDICTED：主机快照给出的目标位置和朝向
var net_target_position: Vector3 = Vector3.ZERO
var net_target_rotation: float = 0.0
var _correction: Vector3 = Vector3.ZERO
## PREDICTED：[序号, 本地预测位置]，收到主机确认后对比误差
var _history: Array = []
var last_prediction_error: float = 0.0
var _dash_velocity: Vector3 = Vector3.ZERO
var _dash_time: float = 0.0
var _invulnerable_time: float = 0.0
var _hurt_flash: float = 0.0
var _mesh: MeshInstance3D = null
var _base_color: Color = Color(0.2, 0.6, 1.0)
## 每个玩家自己的两份材质：身体（顶点色 × 染色）和队伍色部件（槽位颜色 × 染色）。无模型则用 _fallback_mat。
var _body_mat: ShaderMaterial
var _fallback_mat: StandardMaterial3D
var _last_tint := Color.TRANSPARENT
var _team_mat: ShaderMaterial
var _has_model: bool = false
## 程序化身体动作（纯表现，各端按自己看到的位移计算，不走网络）
var _mesh_base: Vector3 = Vector3.ZERO
var _anim_prev_pos: Vector3 = Vector3.ZERO
var _anim_vel: Vector3 = Vector3.ZERO
var _anim_phase: float = 0.0
var _anim_lean: float = 0.0
var _anim_roll: float = 0.0
var _anim_punch: float = 0.0
var _anim_down: float = 0.0
var _ghost_timer: float = 0.0
var _last_hurt_flash: float = 0.0
## 拆件模型的四肢动画；没有 <model>_rig.glb 时为 null（整块模型只做整体动作）
var _rig: PlayerRig = null
## 整块模型网格：残影、剪影用（拆件后 "Mesh" 节点本身没有网格）
var ghost_mesh: Mesh = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _fx_parent: Node = null
## 鼠标瞄准（陨石术等地面投射技能）：每帧射线投射鼠标到地面，存到 aim_point。
var aim_point: Vector3 = Vector3.ZERO
var has_aim: bool = false
## 鼠标瞄准模式：按住左键或右键时激活，角色朝向跟随鼠标
var mouse_aim_active: bool = false


func _ready() -> void:
	GameSession.seed_stream(_rng, "player_m1" + str(net_slot))
	add_to_group("players")
	collision_layer = 1 << 2
	collision_mask = (1 << 0) | (1 << 1)
	if character_id.is_empty():
		character_id = NetConfig.character_id
	var cdef: Dictionary = CharacterCatalog.get_def(character_id)
	max_health = cdef.max_health
	move_speed = cdef.move_speed
	attack_kind = cdef.attack
	attack_damage = cdef.attack_damage
	attack_range = cdef.attack_range
	attack_interval = cdef.attack_interval
	crit_chance = cdef.get("crit_chance", 0.0)
	_bolt_color = cdef.get("bolt_color", Color(0.6, 0.75, 1.0, 0.8))
	_bolt_fx = cdef.get("bolt_fx", "crystal")
	stats = CharacterStats.new(max_health)
	ability_system = AbilitySystem.new()
	for id: String in cdef.skills:
		ability_system.skill_pool.append(id)
	for id: String in cdef.starting:
		ability_system.add_skill(SkillFactory.create(id))
	ability_system.strike_landed.connect(_on_strike_landed)
	ability_system.zone_landed.connect(_on_zone_landed)
	if control == ControlMode.LOCAL or control == ControlMode.PREDICTED:
		if not _talents_set:
			talent_ranks = Talents.ranks(character_id)
		# 本地玩家从设置读取自动施放开关
		auto_cast = Settings.get_value("auto_cast")
	Talents.apply(self, character_id, talent_ranks)
	shield_bash = ability_system.get_skill("shield_bash") as ShieldBash
	_mesh = get_node_or_null("Mesh") as MeshInstance3D
	if _mesh:
		_apply_model()
		if control in [ControlMode.LOCAL, ControlMode.PREDICTED] and DisplayServer.get_name() != "headless":
			_add_compass(cdef.model)
	_fx_parent = get_parent()
	if _mesh:
		_mesh_base = _mesh.position
	_anim_prev_pos = global_position
	if control == ControlMode.PUPPET:
		collision_layer = 0  # 客户端上的他人只是显示
	net_target_position = global_position


func _process(delta: float) -> void:
	_animate_body(delta)


## 程序化身体动作：按实际位移速度计算——跑动时上下颠、前倾、左右轻摆，落步扬尘；
## 冲刺时压低身体并留残影，受击后仰；倒地侧躺。静止时轻微呼吸。
func _animate_body(delta: float) -> void:
	if _mesh == null or delta <= 0.0:
		return
	var moved: Vector3 = (global_position - _anim_prev_pos) * Vector3(1, 0, 1)
	_anim_prev_pos = global_position
	if moved.length() > 6.0:
		moved = Vector3.ZERO  # 瞬移 / 快照跳变
	_anim_vel = _anim_vel.lerp(moved / delta, clampf(delta * 15.0, 0.0, 1.0))
	var speed: float = _anim_vel.length()
	var run: float = clampf(speed / maxf(move_speed, 1.0), 0.0, 1.0)
	var dashing: bool = speed > move_speed * 1.8
	# 步频随速度变化；每半个周期落一次脚
	var prev_phase: float = _anim_phase
	_anim_phase += minf(speed * delta, 0.5) * 3.35 if run > 0.05 else delta * 1.5
	var local_vel: Vector3 = global_transform.basis.inverse() * _anim_vel
	# 前方是 -Z：向前跑时 local_vel.z < 0，绕 X 轴负向旋转 = 头向前倾
	var lean_target: float = 0.0 if dashing else clampf(local_vel.z / maxf(move_speed, 1.0), -1.0, 1.0) * 0.16
	var roll_target: float = clampf(local_vel.x / maxf(move_speed, 1.0), -1.0, 1.0) * -0.1
	_anim_lean = lerpf(_anim_lean, lean_target, clampf(delta * 10.0, 0.0, 1.0))
	_anim_roll = lerpf(_anim_roll, roll_target, clampf(delta * 10.0, 0.0, 1.0))
	# 受击：hurt_flash 刚被点亮时缩一下
	if _hurt_flash > _last_hurt_flash + 0.01:
		_anim_punch = 1.0
	_last_hurt_flash = _hurt_flash
	_anim_punch = move_toward(_anim_punch, 0.0, delta * 6.0)
	_anim_down = move_toward(_anim_down, 1.0 if is_dead else 0.0, delta * (2.65 if is_dead else 3.4))
	var tipping := smoothstep(0.12, 0.92, _anim_down)
	var buckle := sin(PI * _anim_down)
	var bob: float = absf(sin(_anim_phase)) * 0.12 * run
	var breathe: float = sin(_anim_phase * 1.3) * 0.015 * (1.0 - run)
	var stretch: float = 0.25 if dashing else 0.0
	var squash: float = _anim_punch * 0.18
	var sy: float = 1.0 + breathe + stretch * 0.4 - squash - bob * 0.3
	var sxz: float = 1.0 - breathe * 0.5 - stretch * 0.25 + squash * 0.6
	if _rig != null:
		bob = 0.0 if _rig.has_legs else 0.042 * run * absf(sin(_anim_phase))
		sy = 1.0
		sxz = 1.0
		stretch = 0.0
	_mesh.position = _mesh_base + Vector3(0, bob + tipping * 0.23 - buckle * 0.05, 0)
	_mesh.rotation = Vector3(_anim_lean - (0.35 if dashing else 0.0) - buckle * 0.29,
			0.0, _anim_roll + sin(_anim_phase) * 0.05 * run + tipping * 1.45)
	_mesh.scale = Vector3(sxz, sy, sxz * (1.0 + stretch))
	if _rig != null:
		_rig.update(delta, _anim_phase, 0.0 if dashing else run, _anim_punch, _anim_down, dashing)
	if not VfxKit.enabled():
		return
	# 落步扬尘（每落一脚一次，速度够快才有）
	if run > 0.6 and not dashing and int(prev_phase / PI) != int(_anim_phase / PI):
		ParticleFx.burst(_fx_parent, "dust", global_position + Vector3(0, 0.05, 0), 0.25, Color(0.7, 0.62, 0.5, 0.45))
	# 高速位移残影
	_ghost_timer -= delta
	if dashing and _ghost_timer <= 0.0 and ghost_mesh != null:
		_ghost_timer = 0.035
		SkillVfx.ghost_at(_fx_parent, ghost_mesh, global_position, -global_transform.basis.z, _base_color.lightened(0.3), 0.25)


func _physics_process(delta: float) -> void:
	match control:
		ControlMode.PUPPET:
			_puppet_step(delta)
			return
		ControlMode.PREDICTED:
			_predicted_step(delta)
			return
	_update_hurt_flash(delta)
	if control == ControlMode.REMOTE:
		_consume_net_input()  # 倒地时也要消费，否则队列积压、确认序号停住
	if is_dead:
		return
	stats.tick(delta)
	status.tick(delta)
	dodge_cooldown_remaining = maxf(0.0, dodge_cooldown_remaining - delta)
	_invulnerable_time = maxf(0.0, _invulnerable_time - delta)

	if control == ControlMode.LOCAL and not ai_controlled:
		_update_mouse_aim()
		_update_mouse_aim_mode(delta)

	var enemies: Array = _enemies()
	if ai_controlled and bot != null:
		bot.think(self, enemies)
	_move(delta, _desired_direction())

	attack_timer -= delta
	if attack_timer <= 0.0:
		auto_attack()
		attack_timer = attack_interval * stats.attack_interval_multiplier()

	ability_system.tick(delta, enemies, PlayerQuery.alive(get_tree()) if ability_system.has_zones() else [])
	if control == ControlMode.LOCAL and not ai_controlled:
		for i in SKILL_ACTIONS.size():
			if InputMap.has_action(SKILL_ACTIONS[i]) and Input.is_action_just_pressed(SKILL_ACTIONS[i]):
				cast_skill(ability_system.slot_id(i))
		if InputMap.has_action("dash") and Input.is_action_just_pressed("dash"):
			dodge()
	_auto_delay = maxf(0.0, _auto_delay - delta)
	if (auto_cast or ai_controlled) and _auto_delay <= 0.0:
		_auto_cast(enemies)


## 本帧期望移动方向：机器人/测试 move_override > 网络输入（REMOTE）> 键盘。
func _desired_direction() -> Vector3:
	if move_override != Vector3.ZERO:
		return move_override.normalized()
	if control == ControlMode.REMOTE and not ai_controlled:
		if net_facing != Vector3.ZERO:
			facing = net_facing
		return net_move.normalized() if net_move.length_squared() > 0.01 else Vector3.ZERO
	return keyboard_direction()


static func keyboard_direction() -> Vector3:
	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	return Vector3(input_dir.x, 0, input_dir.y).normalized()


## 客户端自己的角色：键盘本地预测移动，逐渐消除与主机位置的误差；战斗全部由主机结算。
func _predicted_step(delta: float) -> void:
	_update_hurt_flash(delta)
	dodge_cooldown_remaining = maxf(0.0, dodge_cooldown_remaining - delta)
	if is_dead:
		global_position = global_position.lerp(net_target_position, 0.2)
		return
	var dir: Vector3 = move_override.normalized() if move_override != Vector3.ZERO else keyboard_direction()
	_move(delta, dir)
	if not ai_controlled:
		_update_mouse_aim()  # 随输入一起发给主机
		_update_mouse_aim_mode(delta)
	# 误差修正：每帧吸收 15%，误差过大（冲锋、被传送）直接对齐
	var step: Vector3 = _correction if _correction.length() > 4.0 else _correction * 0.15
	global_position += step
	_correction -= step
	for h: Array in _history:
		h[1] += step  # 已修正的部分同步到历史，避免下次确认时重复计算


## 记录本帧（输入序号 seq 处理后）的预测位置。
func record_prediction(seq: int) -> void:
	_history.append([seq, global_position])
	if _history.size() > 120:
		_history.pop_front()


## 主机确认已处理到 acked_seq，此时主机位置为 server_pos。
func server_ack(acked_seq: int, server_pos: Vector3) -> bool:
	while not _history.is_empty() and _history[0][0] < acked_seq:
		_history.pop_front()
	if _history.is_empty() or _history[0][0] != acked_seq:
		return false
	var error: Vector3 = (server_pos - _history[0][1]) * Vector3(1, 0, 1)
	last_prediction_error = error.length()
	# 尚未吸收的修正量已经算在 error 里
	_correction = error
	return true


## 客户端上的其他玩家：平滑插值到快照位置。
func _puppet_step(delta: float) -> void:
	_update_hurt_flash(delta)
	var k: float = clampf(delta * 12.0, 0.0, 1.0)
	if global_position.distance_to(net_target_position) > 8.0:
		global_position = net_target_position
	else:
		global_position = global_position.lerp(net_target_position, k)
	rotation.y = lerp_angle(rotation.y, net_target_rotation, k)


func _move(delta: float, direction: Vector3) -> void:
	if _dash_time > 0.0:
		_dash_time -= delta
		velocity = _dash_velocity
	else:
		# 客户端预测：减速、战吼等只在主机结算，用主机同步来的倍率，否则被减速时预测偏快、被往回拉
		var mult: float = net_speed_mult if control == ControlMode.PREDICTED \
				else status.speed_multiplier() * stats.move_speed_multiplier()
		var speed: float = move_speed * mult
		if direction:
			velocity.x = direction.x * speed
			velocity.z = direction.z * speed
			# 瞄准模式：朝向由鼠标控制，不跟随移动方向
			if not mouse_aim_active:
				facing = direction
				rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 0.25)
		else:
			velocity.x = move_toward(velocity.x, 0, move_speed)
			velocity.z = move_toward(velocity.z, 0, move_speed)
	velocity.y = 0.0
	move_and_slide()
	global_position = Vector3(clampf(global_position.x, -ARENA_HALF, ARENA_HALF), 0.0,
			clampf(global_position.z, -ARENA_HALF, ARENA_HALF))


## 闪避翻滚：短距离位移 + 无敌帧。返回是否成功。
func dodge() -> bool:
	if dodge_cooldown_remaining > 0.0 or _dash_time > 0.0:
		return false
	dodge_cooldown_remaining = stats.dodge_cooldown()
	# 闪避方向：优先使用移动方向（WASD），没有移动时用朝向
	var dodge_dir: Vector3 = _desired_direction()
	if dodge_dir.length_squared() < 0.01:
		dodge_dir = facing
	_start_dash(dodge_dir * DODGE_SPEED, DODGE_TIME)
	_invulnerable_time = DODGE_TIME + 0.12 + (0.3 if stats.has_equipment("night_cloak") else 0.0)
	if control == ControlMode.PREDICTED:
		dodge_requested.emit()
	else:  # 客户端预测时特效由主机回放
		SkillVfx.pulse_ring(_fx_parent, global_position, 1.2, Color(0.6, 0.8, 1.0, 0.4), 0.2)
	return true


func _start_dash(v: Vector3, time: float) -> void:
	_dash_velocity = v
	_dash_time = time


func make_context(enemies: Array) -> SkillContext:
	var ctx: SkillContext = SkillContext.new()
	ctx.caster = self
	ctx.origin = global_position
	ctx.facing = facing
	ctx.targets = enemies
	ctx.damage_mult = stats.damage_multiplier()
	ctx.magnet = stats.has_equipment("magnetic_boots")
	ctx.crit_chance = crit_chance + stats.bonus_crit + stats.quality_bonus("crit")
	ctx.crit_mult = 2.0
	if stats.has_equipment("backstab_dagger"):
		ctx.crit_mult = 2.6
	if stats.has_equipment("critical_focus"):
		ctx.crit_chance += 0.08
		ctx.crit_mult = 2.5
	ctx.area_mult = 1.0
	if stats.has_equipment("range_lens"):
		ctx.area_mult *= 1.2
	if stats.has_equipment("grace_staff"):
		ctx.area_mult *= 1.25
	ctx.area_mult *= 1.0 + stats.quality_bonus("area")
	ctx.allies = PlayerQuery.all(get_tree())
	ctx.rng = _rng
	ctx.heal_mult = heal_mult
	# 鼠标瞄准点：本地玩家自己算，主机上的远程玩家来自网络输入；机器人代打时不用
	ctx.aim_point = aim_point
	ctx.has_aim = has_aim and not ai_controlled
	ctx.manual_aim = mouse_aim_active

	return ctx


## 施放技能；未拥有或冷却中返回空字典。use_aim = false 时忽略鼠标瞄准点（自动施放）。
func cast_skill(skill_id: String, use_aim: bool = true) -> Dictionary:
	if is_dead or not ability_system.can_cast(skill_id):
		return {}

	# 施法瞬间：方向性技能自动朝向最近敌人（智能施法）
	var enemies: Array = _enemies()
	_auto_aim_for_skill(skill_id, enemies)

	var skill: Skill = ability_system.get_skill(skill_id)
	var ctx: SkillContext = make_context(enemies)
	ctx.has_aim = ctx.has_aim and use_aim
	ctx.manual_aim = ctx.manual_aim and use_aim  # 自动施放不受鼠标瞄准影响
	ctx.damage_mult *= skill.level_bonus()
	ctx.area_mult *= skill.area_multiplier()  # 技能等级提升范围

	CastModifiers.prepare(skill_id, ctx, ability_system, stats)
	var result: Dictionary = ability_system.cast(skill_id, ctx)
	if result.is_empty():
		return result
	_auto_delay = 0.35
	stats.on_damage_dealt(int(result.get("hits", 0)), float(result.get("damage", 0.0)), false)
	var previous := SkillVfx.source_slot
	SkillVfx.source_slot = net_slot
	_apply_skill_result(skill_id, result, ctx)
	SkillVfx.source_slot = previous

	# 装备后处理效果
	CastModifiers.after_cast(self, skill_id, ctx, result)

	return result


func _apply_skill_result(skill_id: String, result: Dictionary, ctx: SkillContext) -> void:
	match skill_id:
		"taunt":
			if float(result.get("shield", 0.0)) > 0.0:
				stats.add_shield(float(result.shield))
		"charge":
			var end: Vector3 = result.end_position
			end = Vector3(clampf(end.x, -ARENA_HALF, ARENA_HALF), 0.0, clampf(end.z, -ARENA_HALF, ARENA_HALF))
			result.end_position = end
			_start_dash((end - global_position) / CHARGE_TIME, CHARGE_TIME)
			_invulnerable_time = CHARGE_TIME
		"reflect_aura":
			stats.set_aura(float(result.aura_duration), float(result.reflect), float(result.reduction))
		"shadow_step":
			var path: Array = result.get("path", [])
			if path.size() >= 2:
				var end: Vector3 = result.end_position
				end = Vector3(clampf(end.x, -ARENA_HALF, ARENA_HALF), 0.0, clampf(end.z, -ARENA_HALF, ARENA_HALF))
				if MapBase.current:
					end = MapBase.current.find_free(end, 0.6)
				global_position = end
				_invulnerable_time = maxf(_invulnerable_time, 0.25)
		"smoke_bomb":
			_invulnerable_time = maxf(_invulnerable_time, float(result.invulnerable))
	CombatFeedback.play(self, _fx_parent, skill_id, result, ctx)


## 自动攻击。烈焰核心附加燃烧，汲取手套吸血。返回命中数量，便于测试。
## pulse（铁卫）：对 attack_range 内所有存活敌人造成伤害；bolt（元素术士）：射击 attack_range 内最近的敌人。
func auto_attack() -> int:
	var damage: float = attack_damage * stats.damage_multiplier()
	var burn: bool = stats.has_equipment("flame_core")
	var victims: Array = []
	match attack_kind:
		"pulse": victims = _pulse_victims()
		"slash": victims = _slash_victims()
		_: victims = _bolt_victims()
	var dealt_total: float = 0.0
	var contact := global_position
	var surface := "strike_hide"
	var critical := false
	for enemy: Variant in victims:
		var crit: float = 2.6 if stats.has_equipment("backstab_dagger") else 2.0
		var rolled := crit_chance > 0.0 and _rng.randf() < crit_chance
		var dealt: float = damage * (crit if rolled else 1.0)
		if enemy == victims[0] or (rolled and not critical):
			contact = enemy.global_position
			critical = rolled
			if enemy is Enemy and enemy.def != null:
				surface = SfxManager.contact_bank(enemy.def.enemy_id, enemy.has_mod("armored"))
		SkillContext.deal(enemy, dealt, rolled, true)
		dealt_total += dealt
		if burn and enemy.is_alive and "status" in enemy:
			enemy.status.apply_burn(FLAME_CORE_BURN_DPS * stats.damage_multiplier(), 3.0)
	var hits: int = victims.size()
	if hits > 0:
		stats.on_damage_dealt(hits, dealt_total, true)
		var previous := SkillVfx.source_slot
		SkillVfx.source_slot = net_slot
		SkillFx.auto_attack(_fx_parent, self, attack_kind, _bolt_fx, victims, attack_range, burn, _bolt_color)
		if attack_kind != "bolt" or critical:
			var color := _bolt_color if attack_kind == "bolt" else Color("ffd584")
			SkillVfx.contact(_fx_parent, global_position, contact, 3 if critical else 1, color,
					_bolt_fx if attack_kind == "bolt" else "")
		SkillVfx.source_slot = previous
		SfxManager.play_attack(_fx_parent, attack_kind, _bolt_fx)
		var delay := 0.045
		if attack_kind == "bolt":
			delay = global_position.distance_to(contact) / float(SkillVfx.MISSILE_SPEED.get(_bolt_fx, 55.0))
		SfxManager.impact(_fx_parent, surface, contact, delay, critical)
	return hits


@onready var _spawner: Node = get_node_or_null("../EnemySpawner")


func _enemies(center: Vector3 = Vector3.ZERO, radius: float = -1.0) -> Array[Node]:
	if _spawner != null and Engine.is_in_physics_frame() and _spawner.grid.frame == Engine.get_physics_frames():
		return _spawner.grid.enemies if radius < 0 else _spawner.grid.candidates(center, radius)
	return get_tree().get_nodes_in_group("enemies")


func _pulse_victims() -> Array:
	var result: Array = []
	var range_sq: float = attack_range * attack_range
	for enemy: Node in _enemies(global_position, attack_range):
		if not (enemy is Node3D) or not enemy.is_alive:
			continue
		var offset: Vector3 = (enemy as Node3D).global_position - global_position
		offset.y = 0.0
		if offset.length_squared() <= range_sq:
			result.append(enemy)
	return result


## 斩击：attack_range 内最近的敌人 + 它 1.5 米内的敌人（顺劈），最多 3 个。
func _slash_victims() -> Array:
	var first: Array = _bolt_victims()
	if first.is_empty():
		return first
	var center: Vector3 = (first[0] as Node3D).global_position
	for enemy: Node in _enemies(center, 1.5):
		if first.size() >= 3:
			break
		if enemy != first[0] and enemy is Node3D and enemy.is_alive \
				and (enemy as Node3D).global_position.distance_squared_to(center) < 1.5 * 1.5:
			first.append(enemy)
	return first


func _bolt_victims() -> Array:
	var best: Node3D = null
	var best_d: float = attack_range * attack_range
	for enemy: Node in _enemies(global_position, attack_range):
		if not (enemy is Node3D) or not enemy.is_alive:
			continue
		var d: float = ((enemy as Node3D).global_position - global_position).length_squared()
		if d < best_d:
			best_d = d
			best = enemy
	return [best] if best != null else []


## 自动施放：技能好了且附近有敌人就放（近战 6 米、远程 12 米）。
## 反射光环/烟雾弹被围时再放，神圣干预在有人低血或倒地时再放。
func _auto_cast(enemies: Array) -> void:
	var r: float = 12.0 if attack_kind == "bolt" else 6.0
	var near: int = 0
	for e: Node in enemies:
		if e is Node3D and (e as Node3D).global_position.distance_squared_to(global_position) < r * r:
			near += 1
			if near >= 5:
				break
	if near == 0:
		return
	var fallback := ""
	for id: String in ability_system.equipped:
		if (id == "reflect_aura" or id == "smoke_bomb") and near < 5:
			continue
		if id == "divine_intervention" and not _someone_needs_rescue():
			continue
		if ability_system.can_cast(id):
			if ability_system.chain.accepts(id):
				cast_skill(id, false)
				return
			if fallback.is_empty():
				fallback = id
	if not fallback.is_empty():
		cast_skill(fallback, false)


func _someone_needs_rescue() -> bool:
	for p: Node in get_tree().get_nodes_in_group("players"):
		if p.is_dead or p.stats.health_ratio() < 0.45:
			return true
	return false


## source：造成伤害的敌人节点，或描述伤害来源的字符串（用于死亡原因）。
func take_damage(amount: float, source: Variant = null) -> void:
	if is_dead or _invulnerable_time > 0.0:
		return
	var result: Dictionary = stats.receive_damage(amount, _rng.randf())
	stats.damage_received += float(result.taken)
	if float(result.reflect) > 0.0 and source is Node and is_instance_valid(source) and source.has_method("take_damage"):
		source.take_damage(float(result.reflect))
	if result.blocked:
		SkillVfx.pulse_ring(_fx_parent, global_position, 1.5, Color(0.9, 0.9, 1.0, 0.5), 0.15)
		SkillVfx.burst(_fx_parent, "spark", global_position + Vector3(0, 1.2, 0), 0.7, Color(0.9, 0.95, 1.0))
		SfxManager.play(_fx_parent, "block")
		return
	last_damage_source = _describe_source(source)
	var key: String = last_damage_source.split("·")[-1]
	damage_taken_by_source[key] = float(damage_taken_by_source.get(key, 0.0)) + float(result.taken)
	if float(result.taken) > 0.0:
		_hurt_flash = 0.12
		hurt.emit(float(result.taken))
		if float(result.taken) >= 20.0:
			SfxManager.play(_fx_parent, "hurt")
	if not stats.is_alive():
		# 守护天使：免死并回复，优先于回光返照（不消耗装备的一次性效果）
		var guard_invuln: float = stats.try_guardian()
		if guard_invuln >= 0.0:
			_invulnerable_time = maxf(_invulnerable_time, maxf(guard_invuln, 0.5))
			SkillVfx.pillar(_fx_parent, global_position, 0.9, 6.0, Color(1.0, 0.95, 0.7, 0.9))
			SkillVfx.burst(_fx_parent, "star", global_position + Vector3(0, 1.5, 0), 1.8, Color(1.0, 0.95, 0.7))
			SfxManager.play(_fx_parent, "sk_guardian_angel")
			return
	if not stats.is_alive() and stats.try_second_wind():
		_invulnerable_time = maxf(_invulnerable_time, 2.0)
		SkillVfx.burst(_fx_parent, "star", global_position + Vector3(0, 1, 0), 1.6, Color(1.0, 0.9, 0.5))
		SfxManager.play(_fx_parent, "evolve")
		return
	if not stats.is_alive():
		die()


static func _describe_source(source: Variant) -> String:
	if source is Node and is_instance_valid(source) and source.has_method("get_display_name"):
		return source.get_display_name()
	if source is String:
		return source
	return "未知"


func apply_slow(factor: float, duration: float) -> void:
	status.apply_slow(factor, duration)


func die() -> void:
	if is_dead:
		return
	is_dead = true
	if ability_system != null:
		ability_system.chain.clear()
	revive_progress = 0.0
	velocity = Vector3.ZERO
	var reason: String = "被 %s 击倒" % last_damage_source
	print("[%s] died: %s" % [display_name, reason])
	died.emit(reason)


## 槽位确定后刷新身体颜色。
func refresh_color() -> void:
	_base_color = SLOT_COLORS[net_slot % SLOT_COLORS.size()]
	if _has_model:
		_team_mat.set_shader_parameter("tint", _base_color)
		_last_tint = Color.TRANSPARENT


## 被队友救起（多人）：恢复 30% 生命和短暂无敌。
func revive() -> void:
	if not is_dead:
		return
	is_dead = false
	revive_progress = 0.0
	stats.health = stats.max_health * REVIVE_HEALTH_RATIO
	_invulnerable_time = 2.0
	revived.emit()
	SkillVfx.pulse_ring(_fx_parent, global_position, 3.0, Color(0.4, 1.0, 0.5, 0.5), 0.4)


func is_invulnerable() -> bool:
	return _invulnerable_time > 0.0


## 主机收到的远程输入（REMOTE）。
## 远程玩家加入场景树前调用（主机校验过的天赋等级）。
func set_talents(ranks_dict: Dictionary) -> void:
	talent_ranks = ranks_dict
	_talents_set = true


## aim：客户端的鼠标瞄准点；NO_AIM 表示没有（手柄）。
## 连接变更时丢弃上一连接的命令，保留角色、技能、冷却和当前动作。
func reset_remote_input() -> void:
	print_verbose("[Net.Input] reset slot=%d ack=%d queued=%d" % [net_slot, net_input_seq, _net_inputs.size()])
	_net_inputs.clear()
	net_input_seq = 0
	net_move = Vector3.ZERO
	net_facing = facing
	move_override = Vector3.ZERO
	has_aim = false
	mouse_aim_active = false


## 主机：客户端每个物理帧发一条输入，到达时间会抖动（一帧到两条、下一帧一条没有）。
## 先排队，每个物理帧消费一条，主机和客户端走的帧数才一致；只用最新一条会多走/少走，客户端被反复纠正（顿感、松手后还往前滑）。
func apply_net_input(seq: int, move: Vector3, p_facing: Vector3, aim: Vector3 = NO_AIM,
		aim_active: bool = false) -> void:
	var last: int = int(_net_inputs[-1][0]) if not _net_inputs.is_empty() else net_input_seq
	if seq <= last:
		return
	_net_inputs.append([seq, move, p_facing, aim, aim_active])


## 主机每个物理帧取一条排队的输入；积压太多（卡顿后一下子到了一批）时丢掉最旧的追上。
## 队列空时沿用上一条输入（net_move 不变）：远程联机输入是一阵一阵到的，空了就停会让角色走走停停、客户端被反复拉回。
func _consume_net_input() -> void:
	while _net_inputs.size() > NET_INPUT_MAX_BACKLOG:
		_net_inputs.pop_front()
	if _net_inputs.is_empty():
		return
	var inp: Array = _net_inputs.pop_front()
	net_input_seq = inp[0]
	net_move = inp[1]
	var p_facing: Vector3 = inp[2]
	if p_facing.length_squared() > 0.01:
		net_facing = p_facing.normalized()
	var aim: Vector3 = inp[3]
	has_aim = aim != NO_AIM
	if has_aim:
		aim_point = Vector3(aim.x, 0.0, aim.z)
	# 客户端按住鼠标瞄准：朝向以客户端发来的 facing 为准，技能不自动锁敌
	mouse_aim_active = inp[4] and has_aim


## 联机输入里"没有瞄准点"的占位值。
const NO_AIM: Vector3 = Vector3(0, -1000, 0)


## 鼠标射线投射到地面（y = 0），结果写入 aim_point / has_aim。
## 手柄、窗口没有焦点、鼠标在窗口外或没有相机时 has_aim = false（技能回退到自动目标）。
func _update_mouse_aim() -> void:
	has_aim = false
	if Settings.using_pad() or not get_window().has_focus():
		return
	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d()
	if cam == null:
		return
	var mouse: Vector2 = vp.get_mouse_position()
	if not vp.get_visible_rect().has_point(mouse):
		return
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(cam.project_ray_origin(mouse), cam.project_ray_normal(mouse))
	if hit != null:
		aim_point = hit
		has_aim = true


## 鼠标瞄准模式：按住左键或右键时激活，角色朝向跟随鼠标。
func _update_mouse_aim_mode(delta: float) -> void:
	var left_held: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var right_held: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	var mouse_held: bool = left_held or right_held

	mouse_aim_active = mouse_held and has_aim
	if mouse_aim_active:
		var dir: Vector3 = (aim_point - global_position) * Vector3(1, 0, 1)
		if dir.length_squared() > 0.1:
			# 逻辑朝向立即对准鼠标（技能方向准确），模型平滑转过去
			facing = dir.normalized()
			rotation.y = lerp_angle(rotation.y, atan2(-facing.x, -facing.z), clampf(delta * 18.0, 0.0, 1.0))


func add_equipment(item_id: String, quality: int = 0) -> void:
	var first: bool = not stats.has_equipment(item_id)
	stats.add_equipment(item_id, quality)
	if not first:
		# 重复拾取：只升品质 / 强化，不重复叠加固定属性
		SkillVfx.burst(_fx_parent, "star", global_position + Vector3(0, 1, 0), 1.5, EquipmentQuality.color(stats.equipment_quality(item_id)))
		SfxManager.play(_fx_parent, "pickup")
		equipment_upgraded.emit(item_id)
		return
	# 固定属性：首次装备时立即应用
	match item_id:
		"hp_pendant":
			stats.max_health *= 1.25
			stats.health = minf(stats.health, stats.max_health)
		"glass_cannon":
			stats.max_health *= 0.8
			stats.health = minf(stats.health, stats.max_health)
		"crit_amulet":
			crit_chance += 0.12
		"assassin_mark":
			crit_chance += 0.15
		"bulwark_sigil":
			stats.block_chance += 0.1
		"sprint_boots":
			move_speed *= 1.18
		"cd_crystal":
			ability_system.cooldown_mult *= 0.88
		"mana_prism":
			ability_system.cooldown_mult *= 0.85
		"holy_relic":
			heal_mult *= 1.25
	SkillVfx.burst(_fx_parent, "star", global_position + Vector3(0, 1, 0), 1.2)
	SfxManager.play(_fx_parent, "pickup")
	equipment_added.emit(item_id)
	print("[PlayerM1] equipment: %s" % ItemCatalog.equipment_name(item_id))


func heal(amount: float) -> void:
	stats.heal(amount)


func get_health() -> float:
	return stats.health


func get_max_health() -> float:
	return stats.max_health


func _update_hurt_flash(delta: float) -> void:
	if _team_mat == null and _fallback_mat == null:
		return
	var tint: Color = Color.WHITE
	if is_dead:
		tint = Color(0.35, 0.35, 0.35).lerp(Color(0.4, 1.0, 0.5), revive_progress)
	elif _hurt_flash > 0.0:
		_hurt_flash -= delta
		tint = Color(1, 0.3, 0.3)
	elif _invulnerable_time > 0.0:
		tint = Color(0.7, 0.9, 1.0)
	if tint == _last_tint:
		return
	_last_tint = tint
	if _has_model:
		_body_mat.set_shader_parameter("tint", tint)
		_team_mat.set_shader_parameter("tint", _base_color * tint)
	else:
		_fallback_mat.albedo_color = _base_color if tint == Color.WHITE else tint


## 仅本机显示两段职业色弧和朝向箭头，避开敌方危险区的红色完整圆环。
func _add_compass(model: String) -> void:
	var marker := MeshInstance3D.new()
	var geom := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = {"iron_guard": Color("53dafa"), "elementalist": Color("90aaff"),
			"shadow_walker": Color("dc91ff"), "cleric": Color("ffe491")}.get(model, Color.WHITE)
	geom.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	for side in [-1, 1]:
		for i in 20:
			var a := Vector3.FORWARD.rotated(Vector3.UP, side * (0.48 + i * 0.11))
			var b := Vector3.FORWARD.rotated(Vector3.UP, side * (0.59 + i * 0.11))
			for point in [a * 0.92, a, b, b, b * 0.92, a * 0.92]:
				geom.surface_add_vertex(point)
	for point in [Vector3(-0.2, 0, -0.95), Vector3(0, 0, -1.28), Vector3(0.2, 0, -0.95)]:
		geom.surface_add_vertex(point)
	geom.surface_end()
	marker.mesh = geom
	marker.position.y = 0.075
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)


func _apply_model() -> void:
	_base_color = SLOT_COLORS[net_slot % SLOT_COLORS.size()]
	var model: Mesh = ModelLibrary.mesh(CharacterCatalog.get_def(character_id).model)
	if model == null:
		_fallback_mat = (_mesh.get_surface_override_material(0) as StandardMaterial3D).duplicate()
		_mesh.set_surface_override_material(0, _fallback_mat)
		return
	_has_model = true
	ghost_mesh = model
	_mesh.position = Vector3.ZERO
	_body_mat = ModelLibrary.hero_material()
	_team_mat = ModelLibrary.hero_material(_base_color, true)
	var model_id: String = CharacterCatalog.get_def(character_id).model
	var parts: Dictionary = ModelLibrary.rig(model_id)
	if not parts.is_empty():
		# 蒙皮网格由 PlayerRig 驱动，根节点只负责朝向和位移
		_mesh.mesh = null
		_rig = PlayerRig.new()
		_rig.archetype = character_id
		_rig.build(_mesh, parts, _surface_materials)
		return
	_mesh.mesh = model
	var mats: Array = _surface_materials(model)
	for i in mats.size():
		_mesh.set_surface_override_material(i, mats[i])


## 网格每个表面对应的材质："Team" 表面用队伍色，其余读顶点色。
func _surface_materials(m: Mesh) -> Array:
	var team_surface: int = ModelLibrary.surface_index(m, "Team")
	var mats: Array = []
	for i in m.get_surface_count():
		mats.append(_team_mat if i == team_surface else _body_mat)
	return mats


## 播放身体动作（PlayerRig.ACTIONS）。没有拆件模型时忽略。联机时由 SkillVfx.pose 事件在各端调用。
func play_pose(action: String, duration: float = -1.0) -> void:
	if _rig != null:
		_rig.play(action, duration)


## 受击闪红（客户端根据快照血量变化调用）。
func flash_hurt() -> void:
	_hurt_flash = 0.12


func _shake(strength: float) -> void:
	if control == ControlMode.REMOTE:
		SkillVfx.record(["shake", strength, net_slot])  # 只震该玩家自己的屏幕
		return
	SkillVfx.shake(get_tree(), strength, net_slot)


## 施法瞬间智能瞄准：方向性技能自动朝向最近敌人
func _auto_aim_for_skill(skill_id: String, enemies: Array) -> void:
	# 鼠标瞄准模式下不自动转向
	if mouse_aim_active:
		return

	# 需要自动瞄准的技能列表（锥形/直线技能）
	const DIRECTIONAL_SKILLS: Array[String] = ["shield_bash", "charge", "fireball", "ice_lance", "chain_lightning"]

	if not skill_id in DIRECTIONAL_SKILLS:
		return

	# 根据技能类型设置搜索范围
	var search_range: float = 12.0  # 远程技能
	if skill_id in ["shield_bash", "charge"]:
		search_range = 8.0  # 近战技能搜索范围小一些

	# 找最近的存活敌人
	var nearest: Node3D = null
	var best_dist_sq: float = search_range * search_range

	for enemy: Variant in enemies:
		if not (enemy is Node3D):
			continue
		if "is_alive" in enemy and not enemy.is_alive:
			continue

		var dist_sq: float = (enemy.global_position - global_position).length_squared()
		if dist_sq < best_dist_sq:
			best_dist_sq = dist_sq
			nearest = enemy as Node3D

	# 如果找到目标，朝向它
	if nearest != null:
		var dir: Vector3 = (nearest.global_position - global_position) * Vector3(1, 0, 1)
		if dir.length_squared() > 0.01:
			facing = dir.normalized()
			rotation.y = atan2(-facing.x, -facing.z)  # 立即转向，不插值


## 陨石术落地：表现层播放爆炸。
func _on_zone_landed(id: String, point: Vector3) -> void:
	if id == "thunderstorm":
		var previous := SkillVfx.source_slot
		SkillVfx.source_slot = net_slot
		SkillVfx.arc(_fx_parent, point + Vector3(-0.6, 5.7, -0.4), point, Color("a79aff"))
		SkillVfx.source_slot = previous
	SfxManager.impact(_fx_parent, "impact_" + id, point, 0.0, false)


func _on_strike_landed(strike: Dictionary, hits: int) -> void:
	var previous := SkillVfx.source_slot
	SkillVfx.source_slot = net_slot
	if strike.get("kind", "") == "knives":
		if hits > 0:
			_on_zone_landed("fan_of_knives", strike.center)
		SkillVfx.pulse_ring(_fx_parent, strike.center, strike.radius, Color(0.8, 0.8, 0.95, 0.25), 0.2)
		# 刀扇 8 段第二轮：一圈飞刀从身上再次甩出
		SkillVfx.whirlwind(_fx_parent, self, float(strike.radius) * 0.6, 0.35, Color(1.0, 0.5, 0.6, 0.5), "blades", 8)
		SkillVfx.rune(_fx_parent, strike.center, float(strike.radius) * 0.5, Color(1.0, 0.3, 0.45, 0.8), "expand", 0.35)
	else:
		# 陨石落地总是爆炸（没砸到敌人也要看到落点）
		var meteor: Skill = ability_system.get_skill("meteor")
		SkillFx.meteor_landed(_fx_parent, strike.center, strike.radius, strike.get("second_wave", false),
				meteor.get_tier() if meteor != null else 1)
		_on_zone_landed("meteor", strike.center)
	SkillVfx.source_slot = previous
