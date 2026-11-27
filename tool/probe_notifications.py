"""Probe the device notification archive for WeChat/Alipay payment notifications."""

from __future__ import annotations

import collections
import re
import subprocess
import sys

sys.stdout.reconfigure(encoding="utf-8")

RAW = subprocess.run(
    ["adb", "shell", "dumpsys", "notification", "--noredact"],
    capture_output=True,
    check=False,
).stdout.decode("utf-8", "replace")

TEXT = RAW.replace("\r\n", "\n")
LINES = TEXT.splitlines()

print(f"lines: {len(LINES)}")

pkgs = re.findall(r"NotificationRecord\(.*?pkg=([\w\.]+)", TEXT)
print("records by pkg:", collections.Counter(pkgs).most_common(15))

WECHAT = "com.tencent.mm"
ALIPAY = "com.eg.android.AlipayGphone"

for name, pkg in (("微信", WECHAT), ("支付宝", ALIPAY)):
    print(f"\n=== {name} ({pkg}) 出现次数: {TEXT.count(pkg)} ===")
    shown = 0
    for i, line in enumerate(LINES):
        if pkg in line and shown < 6:
            lo, hi = max(0, i - 1), min(len(LINES), i + 4)
            print("---")
            for ctx in LINES[lo:hi]:
                print("   ", ctx.strip()[:180])
            shown += 1
    if shown == 0:
        print("    未出现在通知转储中")

print("\n=== 通道名里含支付/付款关键字 ===")
for m in re.finditer(r"mId='([^']+)', mName=([^,]+)", TEXT):
    cid, cname = m.group(1), m.group(2)
    if any(k in cname for k in ("支付", "付款", "消费", "交易", "收款")):
        print(f"    {cid} -> {cname.strip()}")

print("\n=== 任何含支付关键字的一行（前 10 条）===")
hits = 0
for line in LINES:
    if any(k in line for k in ("支付成功", "付款成功", "消费", "扣款", "到账")) and hits < 10:
        print("   ", line.strip()[:200])
        hits += 1
print(f"    共命中 {hits} 行")
