# Boss 竞技场模式设计文档

## 模式概述

**Boss 竞技场（Boss Arena）** 是一种高难度技巧型挑战模式，玩家需要在持续出现的 Boss 战中依靠精准走位和技能运用生存。这不是割草爽游，而是类似弹幕射击游戏（STG/东方Project）的技巧挑战——高伤害弹幕必须通过走位完全躲避，装备和等级只是辅助，**走位才是生存的关键**。

### 核心特点
- 🎮 **技巧导向**：高伤害弹幕必须靠走位躲避，无法硬吃
- 🎯 **开局即战**：游戏开始后 10 秒内刷出第一个 Boss
- 🎪 **技能预配置**：开局前选择 6 个技能，进入时已激活
- 📉 **小怪极少**：全局最多只刷 50 个小怪（提供基础经验）
- ⏱️ **Boss 持续出现**：每 2 分钟刷新一个新 Boss，不管前一个是否死亡
- 💀 **Boss 叠加**：最多同时存在 3 个 Boss，形成极高压力
- 🎯 **弹幕地狱**：引入新的远程弹幕型 Boss，高伤害需要精准走位
- 🏆 **挑战目标**：生存 15 分钟或击杀 8 个 Boss

---

## 开局技能选择系统

### 技能配置界面

进入 Boss 竞技场前，显示技能配置界面：

```
┌─────────────────────────────────────────────────┐
│        🎯 配置你的技能组合                        │
├─────────────────────────────────────────────────┤
│  当前角色：游侠                                   │
│  可选技能池：（该角色所有已解锁技能）              │
│                                                   │
│  主动技能：                                       │
│  [烈焰之球] [冰霜新星] [闪电链] [多重箭]          │
│  [旋风斩] [剧毒吐息] [神圣之光] [暗影突袭]        │
│                                                   │
│  被动技能：                                       │
│  [攻速提升] [生命恢复] [护盾] [暴击]              │
│  [移速提升] [吸血] [穿透] [范围扩大]              │
│                                                   │
│  已选择技能（6/6）：                              │
│  ┌────┐ ┌────┐ ┌────┐ ┌────┐ ┌────┐ ┌────┐    │
│  │多重│ │闪电│ │冰霜│ │移速│ │护盾│ │吸血│    │
│  │ 箭 │ │ 链 │ │新星│ │提升│ │    │ │    │    │
│  └────┘ └────┘ └────┘ └────┘ └────┘ └────┘    │
│                                                   │
│           [重置选择]      [确认开始]              │
└─────────────────────────────────────────────────┘
```

### 技能系统规则

1. **选择阶段**
   - 从当前角色技能池选择任意 6 个技能
   - 不限制主动/被动比例（可以 6 个主动，也可以 6 个被动）
   - 可以反复调整，直到确认开始

2. **开局状态**
   - 选择的 6 个技能自动激活，均为 **1 级**
   - 携带角色的初始武器（如游侠的基础弓）
   - 玩家等级：1 级

3. **升级机制**
   - 升级时照常获得卡牌选择（3 选 1）
   - 可以升级现有 6 个技能的等级（1→2→3→4→5）
   - 可以替换掉某个技能，换成新技能（从 1 级开始）
   - **与普通模式完全一致，不影响成长路线**

4. **武器系统**
   - 保留原有武器升级和进化系统
   - Boss 战掉落装备可正常拾取

### 推荐技能组合

#### 1. 高机动生存流
- 主动：多重箭、闪电链、冰霜新星
- 被动：移速提升、护盾、吸血

#### 2. 远程风筝流
- 主动：烈焰之球、多重箭、剧毒吐息
- 被动：攻速提升、范围扩大、穿透

#### 3. 坦克硬刚流
- 主动：旋风斩、神圣之光、暗影突袭
- 被动：生命恢复、护盾、吸血

---

## 游戏流程

### 时间轴

| 时间 | 事件 | Boss 数量 | 小怪总数 |
|------|------|-----------|----------|
| 0:00 | 游戏开始，玩家出生（6 个技能已激活） | 0 | 0 |
| 0:10 | 第 1 个 Boss 出现 | 1 | 开始缓慢刷小怪 |
| 2:10 | 第 2 个 Boss 出现 | 1-2 | ≤ 50 |
| 4:10 | 第 3 个 Boss 出现 | 1-3 | ≤ 50 |
| 6:10 | 第 4 个 Boss 出现 | 1-3 | ≤ 50 |
| ... | 每 2 分钟一个新 Boss | 1-3 | ≤ 50 |
| 15:00 | 胜利条件：生存到此 | - | - |

### 胜利条件（二选一）
1. **生存胜利**：坚持 15 分钟
2. **击杀胜利**：击杀 8 个 Boss（约 16 分钟）

### 失败条件
- 玩家死亡（单人模式）
- 所有玩家死亡（联机模式）

---

## Boss 生成规则

### Boss 池设计

分为三类 Boss，每次从对应难度池中随机选择：

#### 1. 近战压制型（30% 概率）
- **腐化骑士**：冲锋 + 召唤 + 高攻速
- **沙之巨像**：震地 + 钻地突袭 + 高血量
- **虚空收割者**：快速冲刺 + 虚空裂隙

#### 2. 远程弹幕型（50% 概率）⭐ 重点
- **霜冻巫妖**：扇形冰弹齐射（3-7发）
- **烬焰暴君**：火焰弹 + 火焰风暴
- **新增：风暴射手**（见下方设计）
- **新增：虚空法师**（见下方设计）

#### 3. 混合战术型（20% 概率）
- **腐木树人**：根须突刺 + 毒区 + 回血

### Boss 属性调整

相比普通模式，Boss 竞技场中的 Boss 有以下调整：

```
血量倍率: 1.3x（更耐打，持久考验走位耐力）
伤害倍率: 2.0x（高伤害，必须躲避，不能硬吃）
移速倍率: 1.0x（不改变，保持可躲避性）
经验倍率: 1.8x（适度加速，不会太快碾压）
```

**设计理念**：
- 高血量让战斗更持久，持续考验走位技巧
- 高伤害强制玩家必须躲避弹幕，而非硬吃
- 适度的经验加速避免前期过于艰难，但不会让玩家快速满级碾压

### Boss 叠加机制

- **同时最多 3 个 Boss**：第 4 个 Boss 出现时机不会推迟，但会等待任意 Boss 死亡后立即出现
- **Boss 互不干扰**：不会相互攻击，共同追击玩家
- **多 Boss 特殊提示**：屏幕上方显示 "⚠️ 多重威胁：3 个 Boss 存活！"

---

## 小怪生成规则

### 限制机制
```gdscript
全局小怪上限: 50 只（整局游戏累计）
同时存活上限: 10 只
刷怪速率: 每 10 秒刷 2-3 只（远低于普通模式）
```

**设计理念**：小怪仅用于提供基础经验，不干扰 Boss 战的核心体验。

### 小怪类型
- **70%** 基础小怪：僵尸、骷髅、食尸鬼
- **20%** 远程小怪：死灵法师
- **10%** 精英小怪：带 1 个随机词缀

### 小怪用途
- 提供少量经验值让玩家升级
- 不会对 Boss 造成干扰
- 达到 50 只上限后，**完全停止刷怪**，进入纯 Boss 战

---

## 新增弹幕 Boss 设计

为了让模式更有挑战性和可玩性，新增两个专为躲避设计的 Boss：

### 🌪️ Boss：风暴射手 (Storm Archer)

**外观**：飘浮的蓝色幽灵射手，手持能量弓，周身环绕风旋

**行为模式**：
- **保持距离**：始终与玩家保持 12-18 米距离
- **移动特点**：飘浮移动，不受地形阻挡

#### 技能组

##### 第 1 阶段（100%-60% 血量）
1. **三连箭** (3 秒 CD)
   - 朝目标发射 3 支能量箭，呈小扇形（15° 间隔）
   - 箭速：20 m/s，可以走位躲避
   - 单箭伤害：90（高伤害！）
   - 特效：蓝色拖尾

2. **散射箭雨** (8 秒 CD)
   - 向空中发射 12 支箭，0.8 秒后落在玩家周围 8 米范围内
   - 每支箭落地前 0.5 秒显示红色预警圈（半径 1.2 米）
   - 单箭伤害：70
   - 需要快速连续走位躲避

##### 第 2 阶段（60%-30% 血量）
3. **螺旋箭阵** (10 秒 CD) ⭐ 新增
   - 以自身为中心，向四周发射 16 支箭（360° 均匀分布）
   - 箭速：18 m/s，缓慢旋转飞行（逆时针旋转 45°/秒）
   - 形成旋转弹幕墙，需要找空隙穿过或远离
   - 单箭伤害：80

##### 第 3 阶段（30%-0% 血量）
4. **追踪箭** (5 秒 CD) ⭐ 新增
   - 发射 5 支紫色追踪箭，持续 4 秒
   - 箭速：12 m/s，会缓慢转向追踪玩家
   - 可以绕柱子/障碍物躲避
   - 单箭伤害：100

5. **终结齐射** (15 秒 CD)
   - 1.5 秒蓄力（脚下蓝色光圈扩大）
   - 朝目标方向发射 9 支密集箭（3 排 × 3 列，间隔 10°）
   - 箭速：25 m/s
   - 单箭伤害：110
   - 预警期间移速 -50%，需要提前走位

---

### 🔮 Boss：虚空法师 (Void Mage)

**外观**：紫色虚空能量构成的人形，双手持虚空法球，身后漂浮魔法符文环

**行为模式**：
- **中等距离**：保持 8-14 米距离
- **传送机制**：血量每降低 15%，短距离传送（5 米范围内随机位置）

#### 技能组

##### 第 1 阶段（100%-60% 血量）
1. **虚空弹** (2.5 秒 CD)
   - 发射 1 个大型紫色能量球（半径 0.5 米）
   - 弹速：15 m/s，直线飞行
   - 伤害：120（超高伤害，必须躲）
   - 特效：紫色粒子拖尾 + 嗡嗡声

2. **虚空裂隙** (10 秒 CD)
   - 在 3 个玩家附近位置生成紫色裂隙（半径 2.5 米）
   - 0.8 秒预警后激活，持续 4 秒
   - DPS：30 点/秒 + 减速 40%
   - 需要快速离开

##### 第 2 阶段（60%-30% 血量）
3. **五芒星阵** (12 秒 CD) ⭐ 新增
   - 在地面绘制紫色五芒星（直径 10 米）
   - 五个角点依次发射虚空弹（间隔 0.3 秒），朝向中心
   - 5 发弹形成封锁网，需要精准走位
   - 单弹伤害：110

##### 第 3 阶段（30%-0% 血量）
4. **虚空弹幕** (6 秒 CD) ⭐ 新增
   - 连续 3 秒，每 0.3 秒发射 1 个虚空弹（共 10 发）
   - 发射方向：左右扫射（-45° → +45°）
   - 弹速：18 m/s
   - 单弹伤害：90
   - 类似东方 Project 弹幕，需要绕圈或穿空隙

5. **虚空脉冲** (20 秒 CD)
   - 2 秒蓄力（周身紫光越来越亮）
   - 全屏大范围攻击（半径 20 米）
   - 伤害：200（致命！）
   - **唯一躲避方法**：找到地图上的"遮蔽物"（石柱/岩石）躲在后面，或跑出 20 米外
   - 鼓励走位和地图利用

---

## 地图选择

为了配合弹幕躲避机制，推荐使用或改造以下地图：

### 推荐地图
1. **霜冻荒原**：开阔地形，适合远距离躲避弹幕
2. **荒芜墓地**：有墓碑和石柱可作为遮蔽物
3. **新增：竞技场地图**（可选）

### 新增地图：虚空竞技场

**尺寸**：60m × 60m 圆形竞技场
**地形**：
- 中心开阔（半径 25m）
- 外圈均匀分布 8 根石柱（可作为遮蔽物）
- 4 个角落有小型障碍物（可绕圈躲追踪弹）

**主题**：虚空紫色地面，星空天空盒，悬浮岩石装饰

---

## 技术实现要点

### 新增文件结构
```
gameplay/
  game_modes/
    boss_arena_mode.gd         # Boss 竞技场主逻辑
    boss_arena_spawner.gd      # Boss 和小怪生成器
    skill_selection_ui.gd      # 开局技能选择界面
  actors/
    storm_archer.gd            # 风暴射手 Boss
    void_mage.gd               # 虚空法师 Boss
    tracking_projectile.gd     # 追踪弹实现
scenes/
  boss_arena_scene.tscn        # Boss 竞技场场景
  skill_selection_scene.tscn   # 技能选择场景
maps/
  void_arena.tscn              # 虚空竞技场地图
```

### 核心代码逻辑

#### skill_selection_ui.gd（伪代码）
```gdscript
class_name SkillSelectionUI extends Control

signal skills_confirmed(selected_skills: Array[String])

var current_character: Character
var available_skills: Array[Skill] = []
var selected_skills: Array[Skill] = []

const MAX_SKILLS: int = 6

func _ready() -> void:
    load_available_skills()
    update_skill_grid()

func load_available_skills() -> void:
    # 从当前角色获取所有已解锁技能
    available_skills = current_character.get_unlocked_skills()

func on_skill_clicked(skill: Skill) -> void:
    if skill in selected_skills:
        selected_skills.erase(skill)
    elif selected_skills.size() < MAX_SKILLS:
        selected_skills.append(skill)
    update_selected_display()

func on_confirm_clicked() -> void:
    if selected_skills.size() == MAX_SKILLS:
        var skill_ids: Array[String] = []
        for skill in selected_skills:
            skill_ids.append(skill.id)
        emit_signal("skills_confirmed", skill_ids)
    else:
        show_warning("请选择 6 个技能")
```

#### boss_arena_spawner.gd（伪代码）
```gdscript
class_name BossArenaSpawner extends Node

const BOSS_INTERVAL: float = 120.0  # 2 分钟
const MAX_BOSSES_ALIVE: int = 3
const MAX_MINIONS_TOTAL: int = 50
const MAX_MINIONS_ALIVE: int = 10
const FIRST_BOSS_DELAY: float = 10.0

var boss_timer: float = FIRST_BOSS_DELAY
var minions_spawned: int = 0
var bosses_killed: int = 0
var bosses_alive: Array[Boss] = []

func _process(delta: float) -> void:
    boss_timer -= delta
    if boss_timer <= 0.0 and bosses_alive.size() < MAX_BOSSES_ALIVE:
        spawn_boss()
        boss_timer = BOSS_INTERVAL
    
    if minions_spawned < MAX_MINIONS_TOTAL:
        spawn_minions_slowly()

func spawn_boss() -> void:
    var boss_type: String = pick_boss_type()
    var boss: Boss = create_boss(boss_type)
    boss.health_scale = 1.3
    boss.damage_scale = 2.0
    boss.xp_multiplier = 1.8
    boss.died.connect(_on_boss_died)
    bosses_alive.append(boss)
    
func pick_boss_type() -> String:
    var roll: float = randf()
    if roll < 0.3:  # 近战 30%
        return ["corrupted_knight", "sand_colossus", "void_reaper"].pick_random()
    elif roll < 0.8:  # 弹幕 50%
        return ["frost_lich", "ember_tyrant", "storm_archer", "void_mage"].pick_random()
    else:  # 混合 20%
        return "rotwood_treant"

func _on_boss_died(boss: Boss) -> void:
    bosses_alive.erase(boss)
    bosses_killed += 1
    if bosses_killed >= 8:
        emit_signal("victory", "击杀胜利")
```

#### storm_archer.gd（伪代码）
```gdscript
extends Boss
class_name StormArcher

func _behavior_velocity(delta: float, dir: Vector3, dist: float) -> Vector3:
    # 技能逻辑
    _timer_a -= delta
    if _timer_a <= 0.0:
        _timer_a = 3.0
        _shoot_triple_arrow(dir)
    
    _timer_b -= delta
    if _timer_b <= 0.0:
        _timer_b = 8.0
        _shoot_scatter_rain()
    
    if phase >= 2:
        _timer_c -= delta
        if _timer_c <= 0.0:
            _timer_c = 10.0
            _shoot_spiral_arrows()
    
    # 保持距离逻辑
    if dist < 12.0:
        return -dir * move_speed() * 0.8  # 后退
    elif dist > 18.0:
        return dir * move_speed() * 0.6   # 靠近
    else:
        return Vector3.ZERO  # 保持距离

func _shoot_triple_arrow(dir: Vector3) -> void:
    for i in 3:
        var angle: float = deg_to_rad((i - 1) * 15)
        var arrow_dir: Vector3 = dir.rotated(Vector3.UP, angle)
        var arrow: Projectile = create_projectile(arrow_dir, 20.0, 90.0)
        arrow.color = Color(0.4, 0.8, 1.0)
```

---

## UI 设计

### Boss 竞技场专用 UI 元素

1. **Boss 计数器**（屏幕右上角）
   ```
   🏆 Boss 击杀: 3 / 8
   ⚠️  当前存活: 2
   ```

2. **小怪计数器**（屏幕右上角）
   ```
   👾 小怪总计: 34 / 50
   ```

3. **下个 Boss 计时**（屏幕上方中央）
   ```
   ⏱️  下个 Boss: 1:23
   ```

4. **多 Boss 警告**（屏幕中央，3 Boss 时显示）
   ```
   ⚠️⚠️⚠️ 极度危险！3 个 Boss 存活！⚠️⚠️⚠️
   ```

5. **Boss 血条**（屏幕上方）
   - 每个存活 Boss 显示独立血条
   - 颜色标识：红色（近战）、蓝色（弹幕）、绿色（混合）
   - 显示 Boss 名称 + 当前阶段

6. **技巧追踪**（屏幕左下角）⭐ 新增
   ```
   🎯 躲避率: 95.2%
   🎪 完美躲避: 23 连击
   💥 被弹幕击中: 3 次
   ```

7. **完美躲避奖励提示**（屏幕中央，触发时显示）
   ```
   ✨ 完美躲避 50 连击！✨
   伤害提升 +20% 持续 10 秒
   ```

---

## 技巧追踪系统

### 躲避判定
```gdscript
# 每当弹幕飞过玩家附近但未击中时
func on_projectile_near_miss(projectile: Projectile, distance: float) -> void:
    if distance < 2.0:  # 2米内算近距离躲避
        dodge_streak += 1
        dodge_count += 1
        update_dodge_stats()
        
        if dodge_streak >= 50:
            trigger_perfect_dodge_bonus()

# 当玩家被弹幕击中时
func on_player_hit_by_projectile() -> void:
    hit_count += 1
    dodge_streak = 0  # 重置连击
    update_dodge_stats()

# 计算躲避率
func calculate_dodge_rate() -> float:
    var total_projectiles = dodge_count + hit_count
    if total_projectiles == 0:
        return 0.0
    return (dodge_count / float(total_projectiles)) * 100.0
```

### 完美躲避奖励
- **50 连击**：+20% 伤害，持续 10 秒
- **100 连击**：+30% 伤害 + +20% 移速，持续 15 秒
- **被击中**：连击重置，奖励消失

---

## 奖励与平衡

### 经验奖励
- Boss 击杀经验：300 × (1 + boss_index * 0.2) × 1.8
- 小怪经验：正常值（不变）
- **适度升级曲线**：预计 8 分钟升到 5 级，15 分钟升到 8 级（不会满级碾压）

### 掉落奖励
- 每个 Boss 必定掉落 1 件装备（蓝色/紫色）
- 第 4、8 个 Boss 掉落金色装备
- 小怪不掉落装备（避免干扰）

### 通关奖励
- **生存奖励**：800 金币 + 1 个史诗装备箱
- **击杀奖励**：额外 +200 金币 × 超额击杀数
- **完美通关**（躲避率 > 90%）：额外 +1 个传奇装备箱 + 称号"弹幕大师"
- **无伤通关**（0 次被击中）：额外 +1 个传奇装备箱 + 称号"完美闪避"

### 难度平衡
- **单人模式**：正常难度
- **2 人联机**：Boss 血量 +40%，伤害 +10%，小怪上限 60
- **推荐角色**：高机动性角色（游侠、盗贼）更容易躲弹幕

---

## 开发优先级

### Phase 1：技能选择系统（1-2 天）
- [ ] 创建 `skill_selection_ui.gd` 和界面场景
- [ ] 从角色技能池读取可用技能
- [ ] 实现技能选择逻辑（6 个上限）
- [ ] 将选择的技能传递给游戏模式
- [ ] 测试开局 6 个技能激活

### Phase 2：核心框架（2-3 天）
- [ ] 创建 `boss_arena_mode.gd` 和基础场景
- [ ] 实现 Boss 定时生成逻辑
- [ ] 实现小怪 50 只上限
- [ ] Boss 计数器 UI
- [ ] 使用现有 Boss 测试

### Phase 3：新增弹幕 Boss（3-4 天）
- [ ] 风暴射手 3D 模型（可用 Blender 工具快速生成）
- [ ] 风暴射手技能实现
- [ ] 虚空法师 3D 模型
- [ ] 虚空法师技能实现
- [ ] 追踪弹和螺旋弹逻辑

### Phase 4：技巧追踪系统（1-2 天）
- [ ] 躲避判定逻辑（弹幕近距离飞过）
- [ ] 躲避率计算和 UI 显示
- [ ] 完美躲避连击系统
- [ ] 完美躲避奖励效果
- [ ] 连击中断和重置

### Phase 5：地图和平衡（2 天）
- [ ] 虚空竞技场地图（可选）
- [ ] 调整现有地图（添加遮蔽物）
- [ ] 数值平衡测试（boss_index 0-7）
- [ ] 多 Boss 同时存在测试

### Phase 6：润色和奖励（1-2 天）
- [ ] 完善 UI（Boss 血条、警告特效）
- [ ] 奖励系统（通关奖励、称号）
- [ ] 音效和音乐（Boss 战专用 BGM）
- [ ] 成就系统（可选）

---

## 测试要点

### 功能测试
- [ ] 技能选择界面能正确显示角色技能池
- [ ] 选择的 6 个技能在开局时已激活（1 级）
- [ ] 升级时可以正常升级/替换技能
- [ ] Boss 每 2 分钟准时出现
- [ ] 最多 3 个 Boss 同时存在
- [ ] 小怪总数不超过 50
- [ ] 击杀 8 个 Boss 后胜利
- [ ] 生存 15 分钟后胜利

### 平衡测试
- [ ] 开局 6 个 1 级技能能应对第一个 Boss
- [ ] 单人通关率在 20%-40%（高难度挑战）
- [ ] 弹幕攻击可以通过走位完全躲避
- [ ] 3 个 Boss 叠加时有压迫感但不是必死
- [ ] 玩家能在 8 分钟内升到 5 级
- [ ] 躲避率能正确反映玩家技巧

### 技巧测试
- [ ] 弹幕伤害足够高，必须躲避（2.0x 伤害倍率）
- [ ] 躲避判定准确（2 米内飞过算近距离躲避）
- [ ] 完美躲避连击能正确累积和重置
- [ ] 完美躲避奖励能正确触发和消失
- [ ] 躲避率 > 90% 是可达成但有难度的目标

### 性能测试
- [ ] 3 个弹幕 Boss + 10 个小怪同时存在，帧率稳定
- [ ] 大量弹幕不影响性能（粒子特效优化）

---

## 未来扩展想法

1. **难度选择**
   - 简单：Boss 间隔 3 分钟，伤害 1.5x，最多 2 个同时存在
   - 普通：当前设计
   - 困难：Boss 间隔 90 秒，伤害 2.5x，最多 4 个同时存在
   - 地狱：Boss 间隔 60 秒，伤害 3.0x，无上限

2. **每日挑战**
   - 固定 Boss 出现顺序
   - 特殊词缀（全部 Boss 带狂暴）
   - 排行榜（最快通关时间 + 躲避率）

3. **Boss 随机词缀**
   - 弹幕加强：弹幕数量 +50%
   - 传送者：Boss 会随机传送
   - 分裂：Boss 死亡后分裂成 2 个小 Boss
   - 狂暴：血量低于 30% 时，攻速 +100%

4. **合作专用机制**
   - 仇恨切换：Boss 会切换目标
   - 配合技：玩家可以合作触发特殊伤害
   - 复活机制：队友可以复活倒地玩家

5. **技能组合预设**
   - 保存常用的 6 技能组合
   - 快速加载预设配置
   - 分享组合给其他玩家

6. **排行榜系统**
   - 最快通关时间
   - 最高躲避率
   - 最长完美躲避连击
   - 无伤通关次数

---

## 总结

**Boss 竞技场模式** 是一个高技巧、高挑战、高回报的新游戏模式，通过以下设计达到目标：

✅ **技巧导向**：高伤害弹幕必须躲避，无法硬吃  
✅ **技能预配置**：开局前选择 6 个技能，进入时已激活  
✅ **不影响成长**：升级机制与普通模式完全一致  
✅ **开局即 Boss**：10 秒后第一个 Boss 出现  
✅ **持续压力**：每 2 分钟新增 Boss，最多 3 个叠加  
✅ **弹幕地狱**：新增 2 个弹幕 Boss + 改进现有远程 Boss  
✅ **走位挑战**：高伤害弹幕必须躲避，装备只是辅助  
✅ **技巧追踪**：躲避率、完美躲避连击、完美躲避奖励  
✅ **小怪极少**：50 只上限，不干扰 Boss 战核心体验  
✅ **不破坏原模式**：独立的游戏模式，不影响原有玩法  

玩家需要在躲避弹幕、应对多个 Boss、管理技能 CD 之间找到平衡，**走位技巧才是生存的关键**，提供完全不同于原模式的游戏体验。
