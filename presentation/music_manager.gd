extends Node
## 每首曲目独立保留播放位置；过渡中改变目标时直接从当前功率衔接。
## 切换规则：Boss 在场 → Boss 曲；敌人 ≥ BATTLE_THRESHOLD → 战斗曲；≤ EXPLORE_THRESHOLD → 探索曲；中间保持不变。
## 每张地图一套：assets/audio/music/<地图 id>_{explore,battle,boss}.ogg，缺失时回退到灰烬王城。

enum State { EXPLORE, BATTLE, BOSS }

const MUSIC_DIR: String = "res://assets/audio/music/"
const FALLBACK_MAP: String = "ashen_city"
const TRACK_NAMES: Dictionary = {State.EXPLORE: "explore", State.BATTLE: "battle", State.BOSS: "boss"}
const FADE_TIME: float = 2.5  # 交叉淡入淡出时间
const EXTENSIONS: Array[String] = ["ogg", "wav"]

## 战斗强度阈值（附近敌人数量），中间留回差：4-5 只时保持当前曲目，避免在临界点来回切
const BATTLE_THRESHOLD: int = 6
const EXPLORE_THRESHOLD: int = 3

## 地图 id（进场前设置；为空时读 NetConfig.map_id）
var map_id: String = ""
var _players: Array[AudioStreamPlayer] = []
var _pulses: Dictionary = {}
var _power := PackedFloat32Array([0, 0, 0])
var _resume := PackedFloat64Array([0.0, 0.0, 0.0])
var _pressure := 0.0
var _layer := 0.0
var _recent_hit := 0.0
var _last_hp := -1.0
var _active_idx: int = 0  # 当前播放的播放器索引
var _state: State = State.EXPLORE
var _streams: Dictionary = {}  # State -> AudioStream
var _transition_timer: float = 0.0
var _is_transitioning: bool = false


func _ready() -> void:
	if map_id.is_empty():
		map_id = NetConfig.map_id
	for state in [State.EXPLORE, State.BATTLE, State.BOSS]:
		var path := track_path(map_id, state)
		var player := cue(self, path, true, -80.0, false)
		_players.append(player)
		_streams[state] = player.stream
		var pulse := path.get_basename() + "_pulse.ogg"
		if ResourceLoader.exists(pulse):
			_pulses[state] = cue(self, pulse, true, -80.0, false)

	_play_on(_active_idx, State.EXPLORE, -80.0)
	_transition_timer = 0.0
	_is_transitioning = true  # 开局从静音淡入（另一个播放器没在播，淡出那半边无影响）


static func cue(parent: Node, path: String, looping: bool, db: float, start: bool = true) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = load(path)
	if player.stream is AudioStreamOggVorbis:
		player.stream.loop = looping
	player.volume_db = db
	player.bus = Settings.MUSIC_BUS
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(player)
	if start and player.is_inside_tree() and DisplayServer.get_name() != "headless":
		player.play()
	return player


## 该地图该状态的曲目路径；地图没有专属曲目时用默认地图的。
static func track_path(p_map_id: String, state: State) -> String:
	for map: String in [p_map_id, FALLBACK_MAP]:
		for ext: String in EXTENSIONS:
			var path: String = "%s%s_%s.%s" % [MUSIC_DIR, map, TRACK_NAMES[state], ext]
			if ResourceLoader.exists(path):
				return path
	return "%s%s_%s.wav" % [MUSIC_DIR, FALLBACK_MAP, TRACK_NAMES[state]]


func _process(delta: float) -> void:
	_recent_hit = maxf(0, _recent_hit - delta)
	_layer = move_toward(_layer, _pressure, delta * 0.7)
	for i: int in _pulses:
		if _players[i].playing:
			# 每四小节留出呼吸，较高压力时逐渐填满鼓层。
			var bar := loop_offset(_players[i].get_playback_position(), _pulses[i].stream.get_length())
			var phrase := bar / maxf(_pulses[i].stream.get_length(), 0.001)
			var rest := smoothstep(0.71, 0.80, phrase) * (1.0 - smoothstep(0.95, 1.0, phrase))
			_pulses[i].volume_linear = _players[i].volume_linear * _layer * 0.45 * (1.0 - rest * (1.0 - _layer))
	if not _is_transitioning:
		return

	_transition_timer += delta
	var t: float = clampf(_transition_timer / FADE_TIME, 0.0, 1.0)
	var ease_t: float = t * t * (3.0 - 2.0 * t)  # smoothstep

	# 交叉淡入淡出
	var target := db_to_linear(_get_target_volume())
	for i in _players.size():
		var end_power := target * target if i == _active_idx else 0.0
		_players[i].volume_linear = sqrt(maxf(0.0, lerpf(_power[i], end_power, ease_t)))

	if _transition_timer >= FADE_TIME:
		_is_transitioning = false
		for i in _players.size():
			if i != _active_idx:
				if _players[i].playing:
					_resume[i] = loop_offset(_players[i].get_playback_position(), _players[i].stream.get_length())
					print_verbose("[Music] suspend track=%s seconds=%.3f" % [TRACK_NAMES[i], _resume[i]])
				_players[i].stop()
				if _pulses.has(i):
					_pulses[i].stop()


func sample(player: Node3D, boss: Dictionary) -> void:
	var hp: float = player.stats.health_ratio()
	if _last_hp >= 0.0 and hp < _last_hp:
		_recent_hit = 3.0
	_last_hp = hp
	var danger := 0
	var group := "enemy_views" if NetConfig.is_client() else "enemies"
	for enemy: Node3D in get_tree().get_nodes_in_group(group):
		var distance := enemy.global_position.distance_squared_to(player.global_position)
		if distance <= 144.0:
			danger += 2 if distance <= 16.0 else 1
			if enemy is Enemy and enemy.is_elite():
				danger += 2
	if _recent_hit > 0:
		danger = maxi(danger, BATTLE_THRESHOLD)
	_pressure = clampf((danger - 6) / 22.0 + maxf(0, 0.4 - hp), 0, 1)
	if not boss.is_empty():
		_pressure = maxf(_pressure, float(boss.phase) / 3.0)
	update_state(danger, not boss.is_empty())


## 根据附近敌人数量和 Boss 存在情况切换状态（由 GameScene 每秒调用一次）。
func update_state(enemy_count: int, has_boss: bool) -> void:
	var new_state: State
	if has_boss:
		new_state = State.BOSS
	elif enemy_count >= BATTLE_THRESHOLD:
		new_state = State.BATTLE
	elif enemy_count <= EXPLORE_THRESHOLD or _state == State.BOSS:
		new_state = State.EXPLORE
	else:
		# 在阈值之间保持当前状态，避免频繁切换
		return

	if new_state != _state:
		_state = new_state
		_transition_to(new_state)


func _transition_to(state: State) -> void:
	for i in _players.size():
		_power[i] = _players[i].volume_linear ** 2
	_active_idx = state
	if not _players[state].playing:
		_play_on(_active_idx, state, _players[state].volume_db)
	print_verbose("[Music] map=%s state=%s" % [map_id, TRACK_NAMES[state]])
	_transition_timer = 0.0
	_is_transitioning = true


static func loop_offset(seconds: float, length: float) -> float:
	return fposmod(maxf(seconds, 0.0), length) if length > 0.0 else 0.0


func _play_on(idx: int, state: State, start_volume_db: float) -> void:
	_players[idx].stream = _streams[state]
	_players[idx].volume_db = start_volume_db
	if is_inside_tree() and DisplayServer.get_name() != "headless":
		var offset := loop_offset(_resume[idx], _streams[state].get_length())
		_players[idx].play(offset)
		if _pulses.has(idx):
			var pulse: AudioStreamPlayer = _pulses[idx]
			pulse.volume_linear = 0.0
			pulse.play(loop_offset(offset, pulse.stream.get_length()))
		print_verbose("[Music] play track=%s seconds=%.3f pulse=%s" % [TRACK_NAMES[state], offset, _pulses.has(idx)])


func _get_target_volume() -> float:
	return -10.0 if _state == State.EXPLORE else -12.0  # 与 v1 相同：战斗曲更满，压低一点让音效在上面


func _exit_tree() -> void:
	stop()
	print_verbose("[Music] released map=%s" % map_id)


## 停止音乐（游戏结束或切换场景）。
func stop() -> void:
	set_process(false)
	for pulse: AudioStreamPlayer in _pulses.values():
		pulse.stop()
	for player in _players:
		player.stop()
	_is_transitioning = false
