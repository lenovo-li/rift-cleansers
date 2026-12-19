extends RefCounted
## 普通生存局的时间线。竞技场有独立的波次和结算规则。

const BOSSES: Array[String] = ["corrupted_knight", "frost_lich", "sand_colossus", "rotwood_treant", "ember_tyrant", "void_reaper"]
const TIMES: Array[float] = [180.0, 360.0, 540.0, 720.0, 900.0, 1080.0]
const RECOVERY_SECONDS := 10.0
const BOSS_CAP := 500
const BOSS_DENSITY := 0.65
const BOSS_ARRIVAL_GRACE := 6.0
const DROPS: Array[float] = [60.0, 180.0, 300.0, 480.0, 660.0, 840.0, 1020.0]


static func boss_id(index: int, map_id: String) -> String:
	var home: int = BOSSES.find(MapCatalog.get_def(map_id).get("boss", ""))
	if home > 0 and home < 4:
		if index == 0:
			return BOSSES[home]
		if index == home:
			return BOSSES[0]
	return BOSSES[clampi(index, 0, BOSSES.size() - 1)]


static func score(victory: bool, seconds: float, level: int, kills: int, arena: bool = false) -> int:
	var base := kills + level * 20
	if not victory:
		return base + int(seconds)
	var elapsed := seconds if arena else maxf(0.0, seconds - TIMES[-1])
	return base + 2000 + int(maxf(0.0, (600.0 if arena else 120.0) - elapsed) * 5.0)


static func clock(t: float) -> String:
	for i in TIMES.size():
		if TIMES[i] > t:
			var left := ceili(TIMES[i] - t)
			return "首领 %d/%d · %d:%02d" % [i + 1, TIMES.size(), left / 60, left % 60]
	return "最终决战"
