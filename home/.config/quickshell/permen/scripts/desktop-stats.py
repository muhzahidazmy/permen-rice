"""Emit one inexpensive Linux system sample; the QML timer owns scheduling."""

import json
from pathlib import Path


def sample() -> dict:
    cpu = [int(value) for value in Path("/proc/stat").read_text().splitlines()[0].split()[1:9]]
    memory = {}
    for line in Path("/proc/meminfo").read_text().splitlines():
        key, value = line.split(":", 1)
        memory[key] = int(value.split()[0])
    total = memory["MemTotal"]
    available = memory["MemAvailable"]
    return {
        "total": sum(cpu),
        "idle": cpu[3] + cpu[4],
        "memoryPercent": round((total - available) / total * 100),
        "memoryUsed": round((total - available) / 1048576, 1),
        "memoryTotal": round(total / 1048576, 1),
        "uptime": int(float(Path("/proc/uptime").read_text().split()[0])),
    }


if __name__ == "__main__":
    try:
        print(json.dumps(sample()))
    except (OSError, ValueError, KeyError, IndexError) as error:
        print(json.dumps({"error": str(error)}))