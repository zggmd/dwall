#!/usr/bin/env python3
"""Average the Mac's system load over a complete hardware reporting interval."""
import plistlib
import subprocess
import time


def read():
    data = subprocess.check_output(["/usr/sbin/ioreg", "-a", "-r", "-c", "AppleSmartBattery"])
    for device in plistlib.loads(data):
        values = device.get("PowerTelemetryData", {})
        if "SystemLoadAccumulatorCount" in values and "AccumulatedSystemLoad" in values:
            return values["SystemLoadAccumulatorCount"], values["AccumulatedSystemLoad"]
    raise SystemExit("No system load telemetry available on this Mac.")


def wait_for_update(previous):
    deadline = time.monotonic() + 150
    while time.monotonic() < deadline:
        time.sleep(1.5)
        count, total = read()
        if count > previous:
            return count, total
    raise SystemExit("No sensor update within 150 seconds.")


if __name__ == "__main__":
    print("Waiting for two power telemetry updates. Keep the workload steady.", flush=True)
    start, total = wait_for_update(read()[0])
    end, updated = wait_for_update(start)
    if updated < total:
        raise SystemExit("Counter reset during measurement.")
    print(f"System load: {(updated-total)/(end-start)/1000:.3f} W ({end-start} samples)")
