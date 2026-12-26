import hashlib
import json
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
TOOLS = ROOT / ".tools" / "bodylab"
OUT = ROOT / "research" / "bodylab"
V = 19347


def read_sections(raw, tiny):
    if tiny:
        return (
            np.frombuffer(raw, "<f4", 14, 0), np.frombuffer(raw, "<f4", 14, 56),
            np.frombuffer(raw, "<i2", V, 168).astype(np.float32) * 0.0001,
            np.frombuffer(raw, "<i1", 14 * V, 38862).reshape(14, V),
            np.frombuffer(raw, "<f4", 14, 112),
        )
    return (
        np.frombuffer(raw, "<f4", 14, 0), np.frombuffer(raw, "<f4", 14, 56),
        np.frombuffer(raw, "<f4", V, 112), np.frombuffer(raw, "<f4", 14 * V, 77500).reshape(14, V), None,
    )


def infer(raw, input_values, tiny):
    means, stdev, intercept, coefficients, scales = read_sections(raw, tiny)
    output = intercept.astype(np.float32).copy()
    for feature in range(14):
        z = np.float32((input_values[feature] - means[feature]) / stdev[feature])
        row = coefficients[feature].astype(np.float32)
        if tiny:
            row *= scales[feature]
        output += z * row
    return output


def fnv(values):
    result = 1469598103934665603
    for byte in values.astype("<f4").tobytes():
        result ^= byte
        result = (result * 1099511628211) & ((1 << 64) - 1)
    return f"{result:x}"


input_values = np.frombuffer((TOOLS / "tiny_test_input.bin").read_bytes(), "<f4")
android_float = np.frombuffer((TOOLS / "android_float.bin").read_bytes(), "<f4")
android_tiny = np.frombuffer((TOOLS / "android_tiny.bin").read_bytes(), "<f4")
python_float = infer((TOOLS / "model.bin").read_bytes(), input_values, False)
python_tiny = infer((TOOLS / "tiny.bin").read_bytes(), input_values, True)
timing = json.loads((TOOLS / "android_timing.json").read_text())
assert len(android_float) == len(android_tiny) == V
assert fnv(android_float) == timing["float_checksum_fnv1a"]
assert fnv(android_tiny) == timing["tiny_checksum_fnv1a"]
report = {
    "status": "pass", "device": "emulator-5558", "target": "x86_64-linux-android24",
    "rendering_performed": False, "input": "fixed synthetic nonmean vector, 14 float32",
    "timing": timing,
    "android_vs_python": {
        "float_max_abs_m": float(np.abs(android_float - python_float).max()),
        "float_mean_abs_m": float(np.abs(android_float - python_float).mean()),
        "tiny_max_abs_m": float(np.abs(android_tiny - python_tiny).max()),
        "tiny_mean_abs_m": float(np.abs(android_tiny - python_tiny).mean()),
        "float_checksum_match": True, "tiny_checksum_match": True,
    },
    "python_float_tiny_max_abs_m": float(np.abs(python_float - python_tiny).max()),
    "command_exit_codes": {"compile": 0, "emulator_launch": 0, "adb_benchmark": 0, "adb_pull": 0, "adb_emu_kill_own_5558": 0},
    "artifacts": {
        "tiny": str((TOOLS / "tiny.bin").resolve()),
        "tiny_sha256": hashlib.sha256((TOOLS / "tiny.bin").read_bytes()).hexdigest(),
        "harness_sha256": hashlib.sha256((TOOLS / "android_tiny_benchmark").read_bytes()).hexdigest(),
    },
}
assert report["android_vs_python"]["float_max_abs_m"] < 1e-5
assert report["android_vs_python"]["tiny_max_abs_m"] < 1e-5
(OUT / "android_metrics.json").write_text(json.dumps(report, indent=2))
print(json.dumps(report, indent=2))
