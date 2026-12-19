"""ENet 多进程压测。--headless 检查同步和负载，不将无头帧率当成渲染性能。"""
import argparse
import json
import statistics
import subprocess
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GODOT = r"D:\tools\Godot_v4.7.2-stable_win64_console.exe"
HEROES = ("iron_guard", "elementalist", "cleric", "shadow_walker")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--count", type=int, default=500)
    ap.add_argument("--seconds", type=int, default=30)
    ap.add_argument("--lag", type=int, default=50)
    ap.add_argument("--players", type=int, choices=(2, 3, 4), default=2)
    ap.add_argument("--headless", action="store_true")
    ap.add_argument("--godot", default=GODOT)
    opt = ap.parse_args()
    tmp = Path(tempfile.mkdtemp(prefix="net_stress_"))
    print("日志目录", tmp, flush=True)
    common = ["--bot", "--port=24598", "--lag=%d" % opt.lag]
    flags = ["--headless", "--max-fps", "60"] if opt.headless else ["--windowed", "--resolution", "1280x720"]
    processes = {}
    try:
        for i in range(opt.players):
            role = "host" if not i else "client%d" % i
            extra = ["--host", "--stress=%d" % opt.count] if not i else ["--join=127.0.0.1"]
            # 主机最后退出，子进程逐个加入，避免把建连时间计入稳态。
            duration = opt.seconds + (3 * opt.players if not i else 0)
            cmd = [opt.godot, "--path", str(ROOT)] + flags + ["--"] + common + extra + [
                "--name=" + role, "--char=" + HEROES[i], "--quit-after=%d" % duration,
                "--net-report=" + (tmp / (role + ".json")).as_posix()]
            with (tmp / (role + ".log")).open("w") as log:
                processes[role] = subprocess.Popen(cmd, stdout=log, stderr=subprocess.STDOUT)
            time.sleep(2)
        for proc in processes.values():
            proc.wait(timeout=opt.seconds + 60)
    finally:
        for proc in processes.values():
            if proc.poll() is None:
                proc.kill()
                proc.wait()
    ok = True
    slots = set()
    for role, proc in processes.items():
        log = (tmp / (role + ".log")).read_text(encoding="utf8", errors="replace")
        report = tmp / (role + ".json")
        if proc.returncode or not report.exists() or "ERROR:" in log:
            print("FAIL", role, "进程或脚本错误", proc.returncode)
            ok = False
            continue
        hist = json.loads(report.read_text(encoding="utf8"))
        steady = [r for r in hist if len(r["players"]) == opt.players and r["welcomed"]
                  and r["enemies"] >= opt.count * 0.9 and r["running"]][3:]
        if len(steady) < 5:
            print("FAIL", role, "人数或敌人数未达标", len(steady))
            ok = False
            continue
        slots.add(steady[-1]["slot"])
        fps = sorted(r["fps"] for r in steady)
        low = fps[len(fps) // 20]
        passed = opt.headless or low >= 60
        if role != "host":
            passed &= (steady[-1]["checked"] > 0 and hist[-1]["mismatches"] == 0
                       and statistics.median(r["enemy_views"] for r in steady) >= opt.count * 0.75
                       and sum(len(r["ack_errors"]) for r in steady) >= len(steady))
        ok &= passed
        speed = "无头" if opt.headless else "FPS 中位数 %d 最低5%% %d" % (statistics.median(fps), low)
        print("OK" if passed else "FAIL", role, speed, "样本 %d 敌人 %d 下行 %.1f KiB/s 差异 %d" % (
            len(steady), statistics.median(r["enemies"] for r in steady),
            statistics.median(r["kb_in"] for r in steady), hist[-1]["mismatches"]))
    ok &= slots == set(range(opt.players))
    print("结果:", "PASS" if ok else "FAIL")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
