import hashlib
import json
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
TOOLS = ROOT / ".tools" / "bodylab"
OUT = ROOT / "research" / "bodylab"
SOURCE_SHA = "d5b810ef256f2009225fc0344f03e13276277428f5e3bc328d4932650484f884"
V = 6449 * 3
F = 12894 * 3
source_path = TOOLS / "model.bin"
raw = source_path.read_bytes()
assert hashlib.sha256(raw).hexdigest() == SOURCE_SHA
assert len(raw) == 1238296
position = 0


def read(dtype, count):
    global position
    result = np.frombuffer(raw, dtype=dtype, count=count, offset=position)
    position += result.nbytes
    return result


means = read("<f4", 14)
stdev = read("<f4", 14)
intercept = read("<f4", V)
offsets = read("<f4", 14 * V).reshape(14, V)
faces = read("<u2", F)
assert position == len(raw)
scales64 = np.abs(offsets).max(axis=1) / 127.0
assert np.all(scales64 > 0)
intercept_q = np.rint(intercept.astype(np.float64) / 0.0001)
assert np.all(np.abs(intercept_q) <= 32767)
coefficients_q = np.clip(np.rint(offsets / scales64[:, None]), -127, 127).astype("<i1")
scales = scales64.astype("<f4")
parts = [
    means.astype("<f4").tobytes(), stdev.astype("<f4").tobytes(), scales.tobytes(),
    intercept_q.astype("<i2").tobytes(), coefficients_q.tobytes(), faces.astype("<u2").tobytes(),
]
tiny_raw = b"".join(parts)
expected_size = 112 + 56 + V * 2 + 14 * V + F * 2
assert len(tiny_raw) == expected_size == 387084
tiny_path = TOOLS / "tiny.bin"
tiny_path.write_bytes(tiny_raw)

check = np.frombuffer(tiny_raw, dtype="<f4", count=42)
assert np.array_equal(check[:14], means) and np.array_equal(check[14:28], stdev)
assert np.array_equal(check[28:42], scales)
assert np.array_equal(np.frombuffer(tiny_raw, dtype="<i2", count=V, offset=168), intercept_q.astype("<i2"))
assert np.array_equal(np.frombuffer(tiny_raw, dtype="<u2", count=F, offset=309720), faces)

rng = np.random.default_rng(20261226)
z = rng.uniform(-1.5, 1.5, (1024, 14)).astype(np.float64)
x = means.astype(np.float64) + z * stdev.astype(np.float64)
z_float = ((x - means) / stdev).astype(np.float32)
float_pred = z_float @ offsets + intercept
z64 = (x - means.astype(np.float64)) / stdev.astype(np.float64)
tiny_pred = np.broadcast_to(intercept_q * 0.0001, (len(x), V)).copy()
for feature in range(14):
    tiny_pred += z64[:, feature, None] * (coefficients_q[feature].astype(np.float64) * float(scales[feature]))[None, :]
error_mm = np.linalg.norm((tiny_pred - float_pred.astype(np.float64)).reshape(-1, 6449, 3), axis=2) * 1000
per_person = error_mm.mean(axis=1)
fixed_z = np.asarray([0.35, -0.45, 0.55, -0.65, 0.75, -0.85, 0.95, -1.05, 1.15, -1.25, 1.35, -1.45, 0.25, -0.25], dtype=np.float64)
fixed_input = (means.astype(np.float64) + fixed_z * stdev.astype(np.float64)).astype("<f4")
(TOOLS / "tiny_test_input.bin").write_bytes(fixed_input.tobytes())
report = {
    "status": "pass", "source_model": str(source_path.resolve()), "source_sha256": SOURCE_SHA,
    "tiny_model": str(tiny_path.resolve()), "tiny_sha256": hashlib.sha256(tiny_raw).hexdigest(),
    "bytes": len(tiny_raw), "header_bytes": 0, "padding_bytes": 0,
    "layout": {
        "means_f32": [0, 56], "stdev_f32": [56, 56], "scales_f32": [112, 56],
        "intercept_i16_0.0001m": [168, 38694], "coefficients_i8_feature_major": [38862, 270858],
        "faces_u16_zero_based": [309720, 77364], "end": 387084,
    },
    "quantization_evaluation": {
        "type": "synthetic_independent_uniform_z_scores", "vectors": 1024,
        "z_range": [-1.5, 1.5], "not_test_subjects": True,
        "mean_abs_coordinate_mm": float(np.abs(tiny_pred - float_pred).mean() * 1000),
        "max_abs_coordinate_mm": float(np.abs(tiny_pred - float_pred).max() * 1000),
        "mean_vertex_error_mm": float(error_mm.mean()),
        "median_per_person_mean_vertex_error_mm": float(np.median(per_person)),
        "p95_per_person_mean_vertex_error_mm": float(np.percentile(per_person, 95)),
    },
    "fixed_nonmean_input": str((TOOLS / "tiny_test_input.bin").resolve()),
    "fixed_nonmean_z": fixed_z.tolist(),
}
(OUT / "tiny_metrics.json").write_text(json.dumps(report, indent=2))
print(json.dumps(report, indent=2))
