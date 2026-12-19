"""M2 联机冒烟测试：启动主机 + 客户端两个无头 Godot 进程（都由机器人操作），
客户端中途被杀掉再用同一令牌重连，最后对比双方记录的状态。

用法: python tests/net_smoke.py [--godot 路径] [--lag 50] [--seconds 60] [--p2p]
--p2p 改用 WebRTC P2P（信令通过临时目录里的文件交换），验证和 ENet 相同的流程。
--lag 是每一端的单向发送延迟（两端都加，往返约 2×lag + 本机开销）。
退出码 0 = 全部检查通过。
"""
import argparse
import json
import os
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_GODOT = r"D:\tools\Godot_v4.7.2-stable_win64_console.exe"
PORT = 24599
TOKEN = "smoketest0001"


def launch(godot, args, log_path):
    cmd = [godot, "--headless", "--max-fps", "60", "--path", ROOT, "--"] + args
    log = open(log_path, "w", encoding="utf-8", errors="replace")
    return subprocess.Popen(cmd, stdout=log, stderr=subprocess.STDOUT), log


def load(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return []


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--godot", default=DEFAULT_GODOT)
    ap.add_argument("--lag", type=int, default=50)
    ap.add_argument("--seconds", type=int, default=60)
    ap.add_argument("--host-map", default="", help="主机用的地图；客户端保持默认，验证换图握手")
    ap.add_argument("--p2p", action="store_true", help="用 WebRTC P2P 代替 ENet")
    ap.add_argument("--arena", action="store_true", help="主机开 Boss 竞技场模式")
    ap.add_argument("--loopback-only", action="store_true", help="仅本机候选，不使用 STUN/TURN")
    ap.add_argument("--stress", type=int, default=0)
    opt = ap.parse_args()
    tmp = tempfile.mkdtemp(prefix="net_smoke_")
    sig = os.path.join(tmp, "signal").replace("\\", "/")
    host_rep, c1_rep, c2_rep = (os.path.join(tmp, n) for n in ("host.json", "client1.json", "client2.json"))
    common = ["--bot", "--port=%d" % PORT, "--lag=%d" % opt.lag]
    if opt.loopback_only:
        common.append("--loopback-only")
    host_mode = ["--p2p-host", "--p2p-dir=" + sig] if opt.p2p else ["--host"]
    join_mode = ["--p2p-join", "--p2p-dir=" + sig] if opt.p2p else ["--join=127.0.0.1"]
    kill_at, gap = opt.seconds * 0.4, 6.0

    host_map = ["--map=" + opt.host_map] if opt.host_map else []
    if opt.stress:
        host_map.append("--stress=%s" % opt.stress)
    if opt.arena:
        host_map.append("--arena")
    host, hlog = launch(opt.godot, host_mode + ["--sample-host", "--name=主机", "--net-report=" + host_rep,
                                    "--quit-after=%d" % (opt.seconds + 5)] + common + host_map, os.path.join(tmp, "host.log"))
    time.sleep(3.0)
    c1, c1log = launch(opt.godot, join_mode + ["--name=客户端", "--token=" + TOKEN,
                                   "--net-report=" + c1_rep] + common, os.path.join(tmp, "client1.log"))
    time.sleep(kill_at)
    c1.kill()
    c1.wait()
    disconnect_wall = time.time()
    time.sleep(gap)
    remaining = opt.seconds - kill_at - gap
    c2, c2log = launch(opt.godot, join_mode + ["--name=客户端", "--token=" + TOKEN,
                                   "--net-report=" + c2_rep, "--quit-after=%d" % remaining] + common,
                       os.path.join(tmp, "client2.log"))
    c2.wait(timeout=remaining + 30)
    host.wait(timeout=60)
    if c2.returncode != 0 or host.returncode != 0:
        print("FAIL 进程退出异常", c2.returncode, host.returncode, tmp)
        return 1
    for f in (hlog, c1log, c2log):
        f.close()
    # P2P 靠 4 秒心跳判定掉线（ENet 约 3 秒），检查窗口放宽一点
    return check(load(host_rep), load(c1_rep), load(c2_rep), disconnect_wall, tmp, 7.0 if opt.p2p else 5.0, opt.arena)


def check(host, c1, c2, disconnect_wall, tmp, takeover_by=5.0, arena=False):
    fails, info = [], []

    def expect(cond, msg):
        (info if cond else fails).append(("OK   " if cond else "FAIL ") + msg)

    expect(len(host) > 10, "主机有 %d 条记录" % len(host))
    w1 = [r for r in c1 if r["welcomed"]]
    w2 = [r for r in c2 if r["welcomed"]]
    expect(len(w1) > 5 and w1[0]["slot"] == 1, "客户端 1 加入并分配到槽位 1")
    expect(len(w2) > 5 and w2[0]["slot"] == 1, "重连后客户端回到槽位 1（令牌匹配）")

    expect(all(r.get("arena") == arena for r in host + w1 + w2), "主机、加入及重连模式一致")
    # 一致性：等级、技能、装备必须一致；敌人数和位置允许快照/延迟误差
    mism, pos_err, enemy_err = 0, [], []
    for r in w1 + w2:
        # 根据客户端已同步的局内时刻对齐，避免以收包时间比较不同升级阶段。
        h = min(host, key=lambda row: abs(row["time"] - r["time"])) if host else None
        if h is None:
            continue
        if abs(h["level"] - r["level"]) > 1:
            mism += 1
        for slot, cp in r["players"].items():
            hp = h["players"].get(slot)
            if hp is None:
                continue
            if cp["skills"] != hp["skills"] or cp["equip"] != hp["equip"] or cp["slots"] != hp["slots"]:
                mism += 1
            dx, dz = cp["pos"][0] - hp["pos"][0], cp["pos"][1] - hp["pos"][1]
            pos_err.append((dx * dx + dz * dz) ** 0.5)
        if h["enemies"] > 0:
            enemy_err.append(abs(r["enemy_views"] - h["enemies"]) / h["enemies"])
    samples = len(w1) + len(w2)
    info.append("INFO 跨时刻采样差异 %d / %d" % (mism, samples))
    for name, rows in (("加入", w1), ("重连", w2)):
        if rows:
            last = rows[-1]
            expect(last["checked"] > len(rows) and last["mismatches"] == 0,
                   "%s后等级/技能/槽位/装备逐包差异 %d / %d" % (name, last["mismatches"], last["checked"]))
            # 另查端到端持续不同步，避免收不到新包时只核对了旧包。
            for slot in ("0", "1"):
                stale = 0
                for r in rows:
                    cp = r["players"].get(slot)
                    aligned = any(abs(h["time"] - r["time"]) <= 0.25 and
                                  all(h["players"].get(slot, {}).get(k) == cp[k] for k in ("slots", "skills", "equip"))
                                  for h in host) if cp else False
                    stale = 0 if aligned else stale + 1
                    if stale >= 2:
                        fails.append("FAIL %s后槽位 %s 连续两次状态未对齐 t=%.2f" % (name, slot, r["time"]))
                        break
    if pos_err:
        pos_err.sort()
        expect(pos_err[len(pos_err) // 2] < 3.0, "玩家位置误差中位数 %.2f m（记录时刻不同步，允许 < 3 m）" % pos_err[len(pos_err) // 2])
    if enemy_err:
        enemy_err.sort()
        expect(enemy_err[len(enemy_err) // 2] < 0.15, "客户端敌人视图数量误差中位数 %.1f%%" % (100 * enemy_err[len(enemy_err) // 2]))

    boss_err = []
    phase_errors = 0
    for r in w1 + w2:
        # 根据客户端已同步的局内时刻对齐，避免以收包时间比较不同升级阶段。
        h = min(host, key=lambda row: abs(row["time"] - r["time"])) if host else None
        if h and h["boss_hp"] > 0 and r["boss_hp"] > 0:
            boss_err.append(abs(h["boss_hp"] - r["boss_hp"]) / max(1.0, h["boss_hp"]))
            if h["boss_phase"] != r["boss_phase"] and abs(h["wall"] - r["wall"]) < 0.3:
                phase_errors += 1
    if boss_err:
        expect(phase_errors <= 1, "Boss 阶段差异 %d 次" % phase_errors)
        boss_err.sort()
        expect(boss_err[len(boss_err) // 2] < 0.1, "Boss 血量误差中位数 %.1f%%（%d 个样本）" % (100 * boss_err[len(boss_err) // 2], len(boss_err)))
    if host and (host[-1]["time"] > 180 or (arena and any(h["boss_hp"] > 0 for h in host))):
        expect(bool(boss_err), "Boss 登场后客户端收到 Boss 状态")

    during = [r for r in host if disconnect_wall + 1.5 < r["wall"] < disconnect_wall + takeover_by]
    expect(any(r["players"].get("1", {}).get("ai") for r in during), "掉线期间主机把槽位 1 交给 AI 托管")
    # 只看客户端 2 在线期间（测试结束时客户端先退出，之后主机又会转为 AI 托管）
    after = [r for r in host if w2 and w2[0]["wall"] + 2 < r["wall"] < w2[-1]["wall"] - 1]
    expect(bool(after) and not any(r["players"].get("1", {}).get("ai", True) for r in after), "重连后槽位 1 恢复玩家控制")
    if w1 and w2:
        before = w1[-1]["players"].get("1", {}).get("skills", [])
        expect(sum(w2[0]["players"]["1"]["skills"]) >= sum(before), "重连后技能等级保留（%s → %s）" % (before, w2[0]["players"]["1"]["skills"]))

    pings = sorted(r["ping"] for r in w1 + w2 if r["ping"] > 0)
    # 旧字段是 F3 的指数衰减峰值，保留它供对比。按每条快照收集确认误差。
    peaks = sorted(r["pred_error"] for r in w1 + w2)
    if peaks:
        info.append("INFO 近期预测误差峰值的中位数 %.2f m" % peaks[len(peaks) // 2])
    errs = sorted(error for r in w1 + w2 for error in r["ack_errors"])
    for name, rows in (("加入", w1), ("重连", w2)):
        if rows:
            start = rows[0]["wall"]
            inputs = [h["players"]["1"]["input_seq"] for h in host
                      if start + 0.5 < h["wall"] < start + 2 and "1" in h["players"]]
            expect(len(inputs) >= 2 and inputs[-1] > inputs[0] > 0, name + "后两秒内主机持续处理新指令")
    expect(len(errs) >= len(w1) + len(w2), "收到 %d 次移动确认" % len(errs))
    kb = sorted(r["kb_in"] for r in w1 + w2 if r["kb_in"] > 0)
    if pings:
        info.append("INFO 往返延迟中位数 %.0f ms" % pings[len(pings) // 2])
    if errs:
        info.append("INFO 移动确认误差 P95 %.2f m，最大 %.2f m" % (errs[int(len(errs)*0.95)], errs[-1]))
        expect(errs[len(errs) // 2] < 1.0, "客户端预测误差中位数 %.2f m" % errs[len(errs) // 2])
    if kb:
        info.append("INFO 客户端下行中位数 %.1f KB/s，最大 %.1f KB/s" % (kb[len(kb) // 2], kb[-1]))
    info.append("INFO 主机最后：t=%.0fs Lv%d 敌人 %d 击杀 %d" % (host[-1]["time"], host[-1]["level"], host[-1]["enemies"], host[-1]["kills"]) if host else "")

    for name in ("host.log", "client1.log", "client2.log"):
        with open(os.path.join(tmp, name), encoding="utf-8", errors="replace") as f:
            errors = [l.strip() for l in f if "ERROR:" in l or "Invalid call" in l]
        expect(not errors, "%s 无引擎或脚本错误%s" % (name, "" if not errors else "：" + errors[0][:160]))

    for line in info + fails:
        print(line)
    print("日志目录:", tmp)
    print("结果:", "PASS" if not fails else "FAIL (%d)" % len(fails))
    return 0 if not fails else 1


if __name__ == "__main__":
    sys.exit(main())
