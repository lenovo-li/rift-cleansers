extends Node3D
## 游戏场景控制器：串起会话、刷怪、掉落、升级面板、HUD 与结算。
## 联机时（NetConfig）额外创建 NetSession：主机运行完整模拟，客户端只显示并上传输入。

## 模拟/测试用：自动选择升级第一项，不弹出暂停面板。
@export var auto_pick_upgrades: bool = false
## 结算时写入本地存档（排行榜、天赋碎片）。模拟/测试脚本关掉，避免污染玩家存档。
@export var record_runs: bool = true

const REVIVE_RADIUS: float = 2.5
const REVIVE_TIME: float = 3.0

@onready var _hud: Control = $UI/HUD
@onready var _upgrade_panel: Control = $UI/UpgradePanel
@onready var _player: CharacterBody3D = $PlayerM1
@onready var _session: GameSession = $GameSession
@onready var _director: SpawnDirector = $GameSession/SpawnDirector
@onready var _spawner: Node3D = $EnemySpawner
@onready var _loot: Node3D = $LootManager

var net: NetSession = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _game_over_panel: Control = null
var _pause_menu: PauseMenu = null
var _invite_panel: P2PPanel = null
var _music: Node = null
var _music_timer: float = 0.0
## 地图随机事件（主机 / 单人）
var events: EventDirector = null
## Boss 竞技场控制器
var _arena_controller: Node = null
## 成就用：Boss 登场时间（-1 = 未登场）、词缀、本地玩家是否倒下过
var _boss_spawn_time: float = -1.0
var _boss_affix: String = ""
var _local_downed: bool = false


func _ready() -> void:
	GameSession.seed_stream(_rng, "game_scene")
	CrashReporter.install(get_tree())
	Settings.apply()  # 命令行直接开局时菜单没跑过，这里再应用一次
	Settings.apply_quality(self)  # 地图（子节点）已按主题复制好环境，这里再按画质开关阴影 / 泛光
	_music = (load("res://presentation/music_manager.gd") as GDScript).new()
	_music.name = "Music"
	add_child(_music)
	
	# Boss 竞技场模式检测
	if BossArenaConfig.is_arena_mode and not NetConfig.is_client():
		print("[GameScene] Boss 竞技场模式启动")
		_setup_boss_arena()
	
	if not NetConfig.is_client():
		events = EventDirector.new()
		events.name = "EventDirector"
		add_child(events)
		events.initialize(NetConfig.map_id, _session, _loot, _spawner)
		events.event_triggered.connect(func(_kind: int, text: String) -> void: _broadcast_toast(text))
	_session.game_over.connect(_on_game_over)
	_session.level_up.connect(_on_level_up)
	_spawner.boss_spawned.connect(_on_boss_spawned)
	_spawner.boss_defeated.connect(func(boss_name: String, is_final: bool) -> void:
		var final_kill: bool = _spawner.boss_defeats >= BossArenaMode.VICTORY_BOSS_KILLS if _arena_controller != null else is_final
		if not final_kill:
			SfxManager.play(self, "boss_clear")
		if _arena_controller != null:
			_broadcast_toast("击败了%s！" % boss_name)  # 竞技场胜负由 BossArenaMode 判定（8 个 Boss）
		elif is_final:
			_session.end_game("击败了全部 Boss！", true)
		else:
			_broadcast_toast("击败了%s！（%d/%d）" % [boss_name, _spawner.boss_defeats, SpawnDirector.BOSS_TIMES.size()]))
	_upgrade_panel.abilities_for = func() -> AbilitySystem: return _player.ability_system
	_upgrade_panel.roll_choices = func() -> Array[Dictionary]:
		return UpgradeSystem.roll_choices(_player.ability_system, _player.stats, _rng)
	_upgrade_panel.chosen.connect(_on_upgrade_chosen)
	_upgrade_panel.refresh_requested.connect(func() -> void:
		if net != null:
			net.send_action(NetSession.Action.REFRESH_UPGRADE, 0))
	_hud.player = _player
	_hud.session = _session
	_hud.spawner = _spawner
	Reactions.on_reaction = _on_reaction
	if NetConfig.bot:
		_player.ai_controlled = true
		_player.bot = PlayerBot.new()
		auto_pick_upgrades = true
		record_runs = false
	register_player(_player)
	_player.died.connect(func(_reason: String) -> void: _local_downed = true)
	
	Achievements.on_unlocked = func(_id: String, title: String) -> void:
		_hud.show_toast("成就解锁：%s" % title, 3.0)
	SkillVfx.reset_counters()
	SkillVfx.warmup(self, _player.global_position)  # 预编译特效着色器，避免第一次施放卡顿
	_player.hurt.connect(func(amount: float) -> void:
		_upgrade_panel.note_hit()
		DamageNumbers.spawn(self, _player.global_position, amount, DamageNumbers.Kind.PLAYER)
		_hud.flash_hurt(amount))
	if NetConfig.is_online():
		_setup_network()
		var reporter: Node = preload("res://net/net_test_reporter.gd").new()
		reporter.name = "NetTestReporter"
		add_child(reporter)

		# Boss竞技场：客户端不运行竞技场逻辑，收到主机统计时再创建 HUD
		if NetConfig.is_client():
			net.arena_stats_received.connect(_on_arena_stats_received)

	await get_tree().process_frame
	if NetConfig.is_client():
		return  # 时间、等级、刷怪都来自主机

	# Boss 竞技场模式：启动
	if _arena_controller != null:
		var arena_mode: Node = _arena_controller.get("arena_mode")
		if arena_mode != null:
			# 设置玩家数量提供者
			arena_mode.player_count_provider = func() -> int: return PlayerQuery.all(get_tree()).size()
			# 应用经验倍率（在这里设置，避免被Talents的wisdom覆盖）
			_session.exp_bonus = Talents.bonus(_player.talent_ranks, _player.character_id, "wisdom")
			_session.exp_bonus += 0.8  # Boss竞技场额外+0.8倍
		_arena_controller.start_arena_mode()
	else:
		# 普通模式：使用 SpawnDirector
		_session.exp_bonus = Talents.bonus(_player.talent_ranks, _player.character_id, "wisdom")
		_director.initialize(_session)
		_director.player_count_provider = func() -> int: return PlayerQuery.all(get_tree()).size()
		_session.player_count_provider = _director.player_count_provider

	_session.start_game()
	SfxManager.play(self, "wave_start")  # 开局音效
	_show_controls()
	# P2P 房主刚开房（还没有好友）：直接弹出邀请面板；之后可以在菜单里继续邀请
	if NetConfig.is_host() and NetConfig.p2p and NetConfig.p2p_dir.is_empty() and not NetConfig.bot \
			and net != null and net.players_by_slot.size() <= 1:
		_open_invite_panel()


func _setup_network() -> void:
	net = NetSession.new()
	net.name = "NetSession"
	net.process_mode = Node.PROCESS_MODE_ALWAYS  # 结算暂停时仍要收发
	add_child(net)
	net.setup(self, _player, _session, _spawner)
	net.toast_received.connect(func(text: String) -> void: _hud.show_toast(text, 3.0))
	net.upgrade_choices_received.connect(_on_remote_upgrade_choices)
	_player.dodge_requested.connect(func() -> void: net.send_action(NetSession.Action.DODGE, 0))
	_upgrade_panel.pause_game = false
	_hud.net = net


func _exit_tree() -> void:
	GameCursor.release()
	SkillVfx.reset_counters()
	VfxKit.release()
	Reactions.on_reaction = Callable()
	Achievements.on_unlocked = Callable()
	Enemy.clear_caches()
	SfxManager.reset_voices()
	HitStop.reset()
	if is_inside_tree():
		get_tree().paused = false


## 玩家加入场景时调用（本地玩家、主机上的远程玩家）。
func register_player(p: CharacterBody3D) -> void:
	# Boss 竞技场：为所有玩家应用选定的技能（包括远程玩家）
	if _arena_controller != null:
		_arena_controller.apply_selected_skills(p)

	p.died.connect(func(_reason: String) -> void: _on_player_down(p))
	p.equipment_added.connect(func(id: String) -> void:
		var q: int = p.stats.equipment_quality(id)
		var text: String = EquipmentQuality.pickup_text(ItemCatalog.equipment_name(id), q, 0, true)
		_toast_to(p.net_slot, "%s — %s" % [text, ItemCatalog.equipment_desc(id)])
		if id == "exp_tome":
			_session.exp_bonus += 0.25)  # 共享等级，全队生效
	p.equipment_upgraded.connect(func(id: String) -> void:
		var q: int = p.stats.equipment_quality(id)
		var enh: int = p.stats.equipment_enhance_level(id)
		_toast_to(p.net_slot, EquipmentQuality.pickup_text(ItemCatalog.equipment_name(id), q, enh, false)))


## 每秒按敌人数量和 Boss 是否在场切换音乐（客户端的数量和 Boss 信息来自主机快照，同样可用）。
func _process(delta: float) -> void:
	# 光标：没有界面时显示十字准星，否则显示系统箭头
	var in_combat: bool = _pause_menu == null and _invite_panel == null and _game_over_panel == null and not _upgrade_panel.is_open()
	GameCursor.set_combat(in_combat)
	
	# Boss 竞技场模式更新
	if _arena_controller != null and not NetConfig.is_client():
		var arena_mode: Node = _arena_controller.get("arena_mode")
		if arena_mode != null:
			arena_mode.update(delta)
	
	_music_timer -= delta
	if _music_timer <= 0.0 and _session.is_running:
		_music_timer = 1.0
		_music.sample(_player, _spawner.get_boss_info())


func _physics_process(delta: float) -> void:
	if NetConfig.is_client() or not _session.is_running:
		return
	_update_revives(delta)


## 倒地的玩家：有存活队友站在 2.5 米内 3 秒即可救起。
func _update_revives(delta: float) -> void:
	for p: Node in get_tree().get_nodes_in_group("players"):
		if not p.is_dead:
			continue
		var helpers := PlayerQuery.alive_in_radius(get_tree(), (p as Node3D).global_position, REVIVE_RADIUS).size()
		var speed := -0.5 if helpers == 0 else 1.0 + 0.5 * (helpers - 1)
		p.revive_progress = clampf(p.revive_progress + delta * speed / REVIVE_TIME, 0.0, 1.0)
		if p.revive_progress >= 1.0:
			p.revive()
			SfxManager.play(self, "revive")
			_broadcast_toast("%s 被救起了" % p.display_name)


func _on_player_down(p: CharacterBody3D) -> void:
	if NetConfig.is_client():
		return
	if PlayerQuery.alive(get_tree()).is_empty():
		_session.end_game("全员倒下（%s 被 %s 击倒）" % [p.display_name, p.last_damage_source] \
				if PlayerQuery.all(get_tree()).size() > 1 else "被 %s 击倒" % p.last_damage_source, false)
	else:
		SfxManager.play(self, "down")
		_broadcast_toast("%s 倒下了！靠近 %d 秒救起，多人协助更快" % [p.display_name, int(REVIVE_TIME)])


func _toast_to(slot: int, text: String) -> void:
	if net != null:
		net.toast_to(slot, text)
	elif slot == 0:
		_hud.show_toast(text, 3.5)


func _broadcast_toast(text: String) -> void:
	if net != null:
		net.broadcast_toast(text)
	else:
		_hud.show_toast(text, 3.0)


## 共享等级：每个玩家各选一次。主机本地玩家用面板，远程玩家由 NetSession 发给对应客户端。
func _on_level_up(_new_level: int) -> void:
	if NetConfig.is_client():
		return
	SfxManager.play(self, "level_up")
	for p: Node3D in PlayerQuery.all(get_tree()):
		SkillVfx.burst(self, "star", p.global_position + Vector3(0, 1, 0), 1.0)
	_hud.flash_level_up()
	if net != null:
		for slot: int in net.players_by_slot:
			if slot != 0:
				net.queue_upgrade(slot)
	if auto_pick_upgrades:
		var choices := UpgradeSystem.roll_choices(_player.ability_system, _player.stats, _rng)
		_apply_upgrade(choices[PlayerBot.upgrade_index(choices, _player.ability_system)])
	else:
		_upgrade_panel.request()


## 客户端：主机发来的五个选项。
func _on_remote_upgrade_choices(choices: Array, remaining: int, can_refresh_count: int) -> void:
	if auto_pick_upgrades:
		net.send_action(NetSession.Action.UPGRADE, PlayerBot.upgrade_index(choices, _player.ability_system))
	else:
		_upgrade_panel.show_remote(choices, remaining, can_refresh_count)


func _on_upgrade_chosen(choice: Dictionary, index: int) -> void:
	if NetConfig.is_client():
		net.send_action(NetSession.Action.UPGRADE, index)
	else:
		_apply_upgrade(choice)


func _apply_upgrade(choice: Dictionary) -> void:
	if not UpgradeSystem.apply(choice, _player.ability_system, _player.stats):
		return
	print("[GameScene] upgrade: %s" % choice.title)
	if choice.type == "skill_up":
		var skill: Skill = _player.ability_system.get_skill(choice.id)
		if skill.level in skill.get_tier_thresholds():
			_hud.show_toast("%s 进化！第 %d 段" % [skill.display_name, skill.get_tier_thresholds().find(skill.level) + 1])
			SkillVfx.burst(self, "star", _player.global_position + Vector3(0, 1.5, 0), 1.6, Color(0.5, 0.85, 1.0))
			SfxManager.play(self, "evolve")


func _on_boss_spawned(boss: Boss) -> void:
	_boss_spawn_time = _session.get_game_time()
	_boss_affix = boss.affix
	SfxManager.play_at(self, "boss_roar", boss.global_position)
	SfxManager.play_at(self, "boss_arrival", boss.global_position)
	preload("res://presentation/boss_cue.gd").play(self, boss.global_position, boss.variant, 1)
	_hud.on_boss_spawned()  # 通知 HUD 启动箭头指示
	boss.phase_changed.connect(func(_phase: int) -> void:
		SfxManager.play_at(self, "boss_phase", boss.global_position)
		HitStop.trigger(get_tree(), 0.08))


## 客户端：第一次收到主机的竞技场统计时创建 HUD，之后只刷新数据。
var _client_arena_hud: Control = null
const BossArenaHUDScript: GDScript = preload("res://ui/boss_arena_hud.gd")

func _on_arena_stats_received(stats: Dictionary) -> void:
	if _client_arena_hud == null:
		_client_arena_hud = BossArenaHUDScript.new()
		_client_arena_hud.anchor_left = 1.0
		_client_arena_hud.anchor_top = 0.0
		_client_arena_hud.anchor_right = 1.0
		_client_arena_hud.anchor_bottom = 0.0
		_client_arena_hud.offset_left = -320
		_client_arena_hud.offset_top = 10
		_client_arena_hud.offset_right = -10
		_client_arena_hud.offset_bottom = 80
		$UI.add_child(_client_arena_hud)
	_client_arena_hud.update_client_stats(stats)


## Boss 竞技场：创建控制器（替代 SpawnDirector 的刷怪节奏、HUD 扩展、技能预配置）。
func _setup_boss_arena() -> void:
	var controller_script: GDScript = load("res://gameplay/game_modes/boss_arena_controller.gd") as GDScript
	_arena_controller = controller_script.new()
	_arena_controller.name = "BossArena"
	add_child(_arena_controller)
	_arena_controller.setup_arena_mode(self)


func _on_reaction(reaction: String, pos: Vector3) -> void:
	if reaction == "ignite":
		SkillVfx.shockwave(self, pos, Reactions.IGNITE_RADIUS, Color(1.0, 0.45, 0.1, 1.0), 0.35)
		SkillVfx.burst(self, "fire", pos + Vector3(0, 0.8, 0), 1.2)
		SfxManager.play(self, "explode")
		HitStop.trigger(get_tree(), 0.04)
	else:
		SkillVfx.burst(self, "shard", pos + Vector3(0, 1, 0), 1.0)
		SfxManager.play(self, "shatter")


func _on_game_over(reason: String, victory: bool) -> void:
	_music.stop()
	_music.cue(self, "res://assets/audio/music/%s.ogg" % ("victory" if victory else "defeat"), false, -10.0)
	print("[GameScene] Game Over: %s (victory=%s, level=%d, kills=%d, time=%.0fs)" % [
		reason, victory, _session.get_player_level(), _spawner.kills, _session.get_game_time()])
	if net != null:
		net.broadcast_game_over(reason, victory)
	if _upgrade_panel.is_open():
		_upgrade_panel.close()
	_close_pause_menu()
	get_tree().paused = true
	var record: Dictionary = {}
	if record_runs:
		record = SaveData.record_run(_player.character_id, NetConfig.map_id, victory, _session.get_game_time(),
				_session.get_player_level(), _spawner.kills, _achievement_context())
	var can_restart: bool = not NetConfig.is_client()
	var summary: Dictionary = net.final_summary if NetConfig.is_client() and net != null else _spawner.summary()
	_game_over_panel = GameOverPanel.build(victory, reason, _session, _spawner.kills, can_restart, record, summary)
	_game_over_panel.restart_requested.connect(_restart)
	_game_over_panel.quit_requested.connect(_quit_to_menu)
	$UI.add_child(_game_over_panel)


## 成就判断用的本局数据。技能段位和装备由主机结算，客户端填 -1（相关成就本局不判断）。
func _achievement_context() -> Dictionary:
	var tiers: int = -1
	var gear: int = -1
	if not NetConfig.is_client():
		tiers = 0
		for id: String in _player.ability_system.pool():
			var skill: Skill = _player.ability_system.get_skill(id)
			if skill != null and skill.fully_evolved():
				tiers += 1
		gear = _player.stats.equipment.size()
	return {"boss_affix": _boss_affix, "players": maxi(1, PlayerQuery.all(get_tree()).size()),
		"boss_fight_time": _session.get_game_time() - _boss_spawn_time if _boss_spawn_time >= 0.0 else -1.0,
		"max_tier_skills": tiers, "equipment": gear, "downed": _local_downed}


func _restart() -> void:
	if net != null:
		net.broadcast_restart()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _quit_to_menu() -> void:
	if net != null:
		net.shutdown()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _input(event: InputEvent) -> void:
	if Settings.track_input(event) and is_instance_valid(_hud) and _session.is_running and not get_tree().paused and _session.game_time < 3.0:
		_show_controls()


func _show_controls() -> void:
	var keys: PackedStringArray = []
	var slots: Array[String] = _player.ability_system.equipped
	for i in slots.size():
		keys.append("%s %s" % [_hud.key_label(i), SkillFactory.display_name(slots[i])])
	var move: String = "".join([Settings.key_name(Settings.key_of("move_up")), Settings.key_name(Settings.key_of("move_left")),
			Settings.key_name(Settings.key_of("move_down")), Settings.key_name(Settings.key_of("move_right"))])
	if Settings.using_pad():
		_hud.show_toast("左摇杆 移动  %s  A 闪避  Back 自动施放  Start 菜单" % "  ".join(keys), 3.0)
	else:
		_hud.show_toast("%s 移动  %s  %s 闪避  T 自动施放  %s 菜单  F3 联机调试" % [move, "  ".join(keys),
				Settings.key_name(Settings.key_of("dash")), Settings.key_name(Settings.key_of("pause"))], 3.0)


func _unhandled_input(event: InputEvent) -> void:
	if NetConfig.is_client():
		_client_input(event)
	if event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).keycode:
			KEY_K:
				if _pause_menu == null and _invite_panel == null and _game_over_panel == null and _session.is_running:
					_upgrade_panel.open_tree()
					get_viewport().set_input_as_handled()
			KEY_T:
				_player.auto_cast = not _player.auto_cast
				Settings.set_value("auto_cast", _player.auto_cast)
				if net != null:
					net.send_action(NetSession.Action.AUTO_CAST, int(_player.auto_cast))
			KEY_TAB:
				_hud.toggle_items()
				get_viewport().set_input_as_handled()
			KEY_F3:
				_hud.toggle_debug()
	if event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_BACK:
		_player.auto_cast = not _player.auto_cast  # 手柄 Back = T（自动施放）
		Settings.set_value("auto_cast", _player.auto_cast)
		_hud.show_toast("自动施放：%s" % ("开" if _player.auto_cast else "关"), 1.5)
		if net != null:
			net.send_action(NetSession.Action.AUTO_CAST, int(_player.auto_cast))
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_open_pause_menu()


## Esc：暂停菜单（继续 / 设置 / 回主菜单）。结算和选升级时不弹。
func _open_pause_menu() -> void:
	if _pause_menu != null or _invite_panel != null or _game_over_panel != null or _upgrade_panel.is_open():
		return
	SfxManager.play(self, "ui_open")
	var solo: bool = not NetConfig.is_online()
	_pause_menu = PauseMenu.build(solo)
	_pause_menu.show_invite = NetConfig.is_host() and NetConfig.p2p
	_pause_menu.resume_requested.connect(_close_pause_menu)
	_pause_menu.quit_requested.connect(_quit_to_menu)
	_pause_menu.invite_requested.connect(func() -> void:
		_close_pause_menu()
		_open_invite_panel())
	$UI.add_child(_pause_menu)
	if solo:
		get_tree().paused = true


## P2P 房主：邀请面板（打开时暂停游戏，好友连上后关闭继续）。
func _open_invite_panel() -> void:
	if _invite_panel != null or _game_over_panel != null:
		return
	_invite_panel = P2PPanel.build(true)
	_invite_panel.closed.connect(func() -> void: _invite_panel = null)
	$UI.add_child(_invite_panel)
	if net != null and net.players_by_slot.size() > 1:
		net.broadcast_toast("房主正在邀请好友，游戏暂停中")


func _close_pause_menu() -> void:
	if _pause_menu == null:
		return
	SfxManager.play(self, "ui_close")
	_pause_menu.queue_free()
	_pause_menu = null
	if not NetConfig.is_online():
		get_tree().paused = false


## 客户端：技能键交给主机结算；闪避本地预测（dodge_requested 信号负责上传）。
func _client_input(event: InputEvent) -> void:
	if _player.is_dead:
		return
	for i in _player.SKILL_ACTIONS.size():
		if event.is_action_pressed(_player.SKILL_ACTIONS[i]):
			net.send_action(NetSession.Action.SKILL, i)
	if event.is_action_pressed("dash"):
		_player.dodge()
