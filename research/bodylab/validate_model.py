import hashlib
import json
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
model_path = ROOT / ".tools" / "bodylab" / "model.bin"
metrics_path = ROOT / "research" / "bodylab" / "metrics.json"
raw = model_path.read_bytes()
expected = 112 + 19347 * 4 + 14 * 19347 * 4 + 12894 * 3 * 2
assert len(raw) == expected
position = 0


def read(dtype, shape):
    global position
    value = np.frombuffer(raw, dtype=dtype, count=int(np.prod(shape)), offset=position).reshape(shape)
    position += value.nbytes
    return value


means = read("<f4", (14,))
stdev = read("<f4", (14,))
intercept = read("<f4", (19347,))
offsets = read("<f4", (14, 19347))
faces = read("<u2", (12894, 3))
assert position == len(raw)
assert np.isfinite(means).all() and np.isfinite(stdev).all() and (stdev > 0).all()
assert np.isfinite(intercept).all() and np.isfinite(offsets).all()
assert int(faces.min()) == 0 and int(faces.max()) == 6448
metrics = json.loads(metrics_path.read_text())
assert metrics["counts"]["train_test_group_overlap"] == 0
assert metrics["model"]["reconstruction_max_abs_m"] <= 1e-6
assert metrics["model"]["sha256"] == hashlib.sha256(raw).hexdigest()
assert np.allclose(means, list(metrics["train_feature_means"].values()), rtol=1e-6, atol=1e-6)
assert np.allclose(stdev, list(metrics["train_feature_stdev"].values()), rtol=1e-6, atol=1e-6)
mean_output = intercept.reshape(6449, 3)
assert np.isfinite(mean_output).all() and 1.0 < np.ptp(mean_output[:, 1]) < 2.2
result = {
    "status": "pass", "bytes": len(raw), "consumed_bytes": position,
    "sha256": hashlib.sha256(raw).hexdigest(), "arrays_finite": True,
    "positive_stdev": True, "face_index_min": int(faces.min()), "face_index_max": int(faces.max()),
    "all_test_reconstruction_max_abs_m": metrics["model"]["reconstruction_max_abs_m"],
    "train_test_group_overlap": 0,
}
(ROOT / "research" / "bodylab" / "validation.json").write_text(json.dumps(result, indent=2))
print(json.dumps(result, indent=2))
