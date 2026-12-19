class_name PerPeerBudget extends RefCounted
## 每个客户端的发送预算控制：限制每秒发送字节数，优先发视野内和高优先级的内容。
## WebRTC 的不可靠通道在拥塞时会排队而不是丢弃，所以主动控制发送速率，避免缓冲区积压导致延迟累积。

## 每个客户端每秒最多发这么多字节（含协议开销）
const BUDGET_PER_SEC: int = 40 * 1024  # 40 KB/s，约 320 Kbps，适合 1-2 Mbps 的上行
## 视野半径：只发这个范围内的敌人（世界坐标）
const VISION_RADIUS: float = 120.0
## Boss 和精英无视视野限制，始终发送
const ALWAYS_SEND_ELITE: bool = true

var peer_id: int = 0
var player_slot: int = 0
var budget_remaining: float = 0.0  # 当前剩余字节预算（每秒补充）
var last_player_pos: Vector3 = Vector3.ZERO


func _init(p_peer: int, p_slot: int) -> void:
	peer_id = p_peer
	player_slot = p_slot
	budget_remaining = BUDGET_PER_SEC


## 每轮先发送首领、精英，近敌与远敌分别轮转，避免固定尾部长期收不到更新。
var _near_cursor := 0
var _far_cursor := 0


func select_enemies(enemies: Array) -> Array:
	var selected := []
	var near := []
	var far := []
	for enemy: Enemy in enemies:
		var d := enemy.global_position.distance_squared_to(last_player_pos)
		if enemy is Boss or enemy.is_elite():
			selected.append(enemy)
		elif d <= 144.0:
			near.append(enemy)
		elif d <= VISION_RADIUS * VISION_RADIUS:
			far.append(enemy)
	# 留出玩家、世界和表现的发送空间。每 100 ms 最多约 2.6 KiB 敌群。
	var room := maxi(0, 232 - selected.size())
	var close := mini(near.size(), maxi(room - mini(64, far.size()), 0))
	_near_cursor = _rotate(selected, near, _near_cursor, close)
	_far_cursor = _rotate(selected, far, _far_cursor, room - close)
	return selected


static func _rotate(out: Array, items: Array, cursor: int, limit: int) -> int:
	if items.is_empty():
		return 0
	var n := mini(limit, items.size())
	for i in n:
		out.append(items[(cursor + i) % items.size()])
	return (cursor + n) % items.size()


## 每帧调用：补充预算
func update(delta: float) -> void:
	budget_remaining = minf(budget_remaining + BUDGET_PER_SEC * delta, BUDGET_PER_SEC * 0.2)


## 尝试消耗预算，返回是否允许发送
func try_spend(size: int) -> bool:
	if budget_remaining >= size:
		budget_remaining -= size
		return true
	return false


## 检查敌人是否在视野内（精英和 Boss 始终算在内）
func is_enemy_visible(enemy: Node3D, is_elite: bool, is_boss: bool) -> bool:
	if ALWAYS_SEND_ELITE and (is_elite or is_boss):
		return true
	return enemy.global_position.distance_to(last_player_pos) <= VISION_RADIUS
