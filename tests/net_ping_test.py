"""网络延迟测试：主机 + 客户端（都是机器人），跑 N 秒后打印客户端 ping 随时间变化。

用法: 
  python tests/net_ping_test.py --seconds 60 --lag 0      # 局域网
  python tests/net_ping_test.py --seconds 60 --lag 50     # 模拟同城 (50ms 单向延迟)
  python tests/net_ping_test.py --seconds 60 --lag 100    # 模拟跨省 (100ms 单向延迟)
  python tests/net_ping_test.py --both-windowed           # 带窗口运行（调试用）
"""
import argparse
import json
import os
import subprocess
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = r"D:\tools\Godot_v4.7.2-stable_win64_console.exe"

ap = argparse.ArgumentParser()
ap.add_argument("--seconds", type=int, default=60)
ap.add_argument("--lag", type=int, default=0)
ap.add_argument("--both-windowed", action="store_true", help="主机和客户端都开窗口渲染（更接近真实）")
opt = ap.parse_args()
tmp = tempfile.mkdtemp(prefix="net_ping_")
rep = os.path.join(tmp, "client.json")
host_rep = os.path.join(tmp, "host.json")
common = ["--bot", "--port=24611", "--lag=%d" % opt.lag]
head_host = [] if opt.both_windowed else ["--headless"]
head_client = [] if opt.both_windowed else ["--headless"]
host = subprocess.Popen([GODOT] + head_host + ["--path", ROOT, "--", "--host", "--name=H",
                        "--net-report=" + host_rep, "--quit-after=%d" % (opt.seconds + 5)] + common,
                        stdout=open(os.path.join(tmp, "host.log"), "w", encoding="utf-8", errors="replace"),
                        stderr=subprocess.STDOUT)
time.sleep(3)
client = subprocess.Popen([GODOT] + head_client + ["--path", ROOT, "--", "--join=127.0.0.1", "--name=C",
                          "--token=pingtest01", "--net-report=" + rep, "--quit-after=%d" % opt.seconds] + common,
                          stdout=open(os.path.join(tmp, "client.log"), "w", encoding="utf-8", errors="replace"),
                          stderr=subprocess.STDOUT)
try:
    client.wait(timeout=opt.seconds + 60)
    host.wait(timeout=60)
finally:
    for p in (client, host):
        if p.poll() is None:
            p.kill()
data = json.load(open(rep, encoding="utf-8")) if os.path.exists(rep) else []
host_data = json.load(open(host_rep, encoding="utf-8")) if os.path.exists(host_rep) else []
print("samples client=%d host=%d  log dir %s" % (len(data), len(host_data), tmp))
errs = [r.get("pred_error", 0) for r in data]
pings = [r.get("ping", 0) for r in data if r.get("ping", 0) > 0]
if errs:
    errs_sorted = sorted(errs)
    print("pred_error avg=%.3f p90=%.3f max=%.3f" % (sum(errs) / len(errs), errs_sorted[int(len(errs) * 0.9)], errs_sorted[-1]))
if pings:
    print("ping avg=%.1f max=%.1f" % (sum(pings) / len(pings), max(pings)))
# 主机端：检查最后一个报告点的 RPC 流量分布
if host_data:
    last = host_data[-1]
    rates = last.get("rpc_rates", {})
    if rates:
        print("主机 RPC 流量（最后时刻）:")
        for method in sorted(rates.keys(), key=lambda k: rates[k], reverse=True)[:5]:
            print("  %s: %.1f KB/s" % (method, rates[method] / 1024.0))
print("\n客户端 ping 采样:")
for r in data[:: max(1, len(data) // 10)]:
    print("ping=%7.1f pred_err=%.3f fps=%5.1f in=%5.1fKB/s" % (
        r.get("ping", -1), r.get("pred_error", -1), r.get("fps", -1), r.get("kb_in", -1)))
