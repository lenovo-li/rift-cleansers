extends RefCounted
## 主机保留未结束的预警。新加入、丢包后恢复时按主机时钟补播一次。
var active := {}
var _seen := {}
var _serial := 0


func record(ev: Array, now: float) -> void:
	_serial += 1
	var index := 4 if ev[0] == "telegraph" else 3
	active[_serial] = [now + float(ev[index]), ev]


func prune(now: float) -> void:
	for id in active.keys():
		if active[id][0] <= now:
			active.erase(id)


func apply(entries: Dictionary, now: float, replay: Callable) -> void:
	for id in _seen.keys():
		if not entries.has(id):
			_seen.erase(id)
	for id in entries:
		if _seen.has(id):
			continue
		_seen[id] = true
		var left := float(entries[id][0]) - now
		if left <= 0:
			continue
		var ev: Array = entries[id][1].duplicate()
		var index := 4 if ev[0] == "telegraph" else 3
		if ev[0] == "blast":
			ev.resize(5)
			if ev[4] == null:
				ev[4] = Color(1, 0.35, 0.1, 0.45)
			ev.append(maxf(0, float(ev[index]) - left))
		else:
			ev[index] = minf(left, float(ev[index]))
		replay.call(ev)
