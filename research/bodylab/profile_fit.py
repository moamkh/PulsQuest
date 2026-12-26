import hashlib
import json
import os
import sys
import time
import zipfile
from pathlib import Path, PurePosixPath

os.environ.setdefault("OMP_NUM_THREADS", "2")
os.environ.setdefault("OPENBLAS_NUM_THREADS", "2")
os.environ.setdefault("MKL_NUM_THREADS", "2")
sys.dont_write_bytecode = True

import numpy as np

from data import ROOT, TOOLS, load_labels, load_meshes, mean_at, volumes
from geometry import build_landmarks, measure, measure_all
from train_ridge import ALPHA, FEATURES, SEED, basic_inputs, correlation, label, predict, split_groups

OUTPUT = ROOT / "research" / "bodylab"
DELTA = TOOLS / "profile_delta.bin"
V2_FILES = [TOOLS / "model.bin", OUTPUT / "train_ridge.py", OUTPUT / "metrics.json"]


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def explicit_groups(archive, suffix):
    result = {}
    with zipfile.ZipFile(archive) as stream:
        for info in stream.infolist():
            if info.filename.lower().endswith(suffix):
                path = PurePosixPath(info.filename)
                group = path.parent.name
                if group not in ("female", "male"):
                    raise RuntimeError("Unexpected dataset group label")
                result[path.stem] = group
    return result


def load_v2_inputs():
    vertices, ids, hashes, faces = load_meshes()
    measurement_groups = explicit_groups(TOOLS / "bodymeasurement_mat.zip", ".mat")
    mesh_groups = explicit_groups(TOOLS / "caesar6449v_nicp_fits.zip", ".obj")
    paired = set(measurement_groups) & set(mesh_groups)
    disagreements = sum(measurement_groups[key] != mesh_groups[key] for key in paired)
    if (len(paired) != 4132 or disagreements
            or any(key not in measurement_groups or key not in mesh_groups for key in ids)):
        raise RuntimeError("Explicit dataset group validation failed")
    group = np.asarray([mesh_groups[key] == "male" for key in ids], dtype=np.float64)
    rows = load_labels(ids)
    extent = np.ptp(vertices, axis=1)
    volume = volumes(vertices, faces) * 1000
    x = basic_inputs(rows, ids, volume)
    ranges = {
        "height": (130, 205), "weight_proxy": (30, 200), "neck": (25, 60),
        "wrist": (10, 25), "ankle": (15, 40), "shoulder": (70, 180),
        "chest": (50, 180), "narrow_waist": (45, 160), "navel": (50, 180),
        "hips": (50, 180), "left_arm": (12, 60), "right_arm": (12, 60),
        "thigh": (25, 100), "calf": (25, 60),
    }
    criteria = {
        "mesh_width_m": (extent[:, 0] >= 0.45) & (extent[:, 0] <= 1.20),
        "mesh_height_m": (extent[:, 1] >= 1.30) & (extent[:, 1] <= 2.05),
        "mesh_depth_m": (extent[:, 2] >= 0.12) & (extent[:, 2] <= 0.55),
        "mesh_tailor_height_abs_diff_le_0_20m": np.abs(extent[:, 1] - x[:, 0] / 100) <= 0.20,
    }
    for j, name in enumerate(FEATURES):
        if name not in ("shoulder", "narrow_waist", "left_arm", "right_arm", "thigh"):
            low, high = ranges[name]
            criteria[name] = np.isfinite(x[:, j]) & (x[:, j] >= low) & (x[:, j] <= high)
    usable = np.logical_and.reduce(list(criteria.values()))
    vertices = vertices[usable].copy()
    ids = [ids[i] for i in np.flatnonzero(usable)]
    hashes = [hashes[i] for i in np.flatnonzero(usable)]
    group = group[usable]
    x, volume = x[usable], volume[usable]
    train, test, group_count, duplicate_rows, overlap = split_groups(ids, hashes)

    raw_mean = mean_at(vertices, train)
    raw_height = float(np.ptp(raw_mean[:, 1]))
    pelvis = np.flatnonzero((raw_mean[:, 1] >= 0.48 * raw_height) & (raw_mean[:, 1] <= 0.58 * raw_height))
    vertices[:, :, 0] -= np.median(vertices[:, pelvis, 0], axis=1)[:, None]
    vertices[:, :, 2] -= np.median(vertices[:, pelvis, 2], axis=1)[:, None]
    vertices[:, :, 1] -= vertices[:, :, 1].min(axis=1)[:, None]
    mean = mean_at(vertices, train)
    low = mean[:, 1] < 0.08 * np.ptp(mean[:, 1])
    low_z = np.sort(mean[low, 2])
    front_back = float(low_z[-max(1, len(low_z) // 5):].mean() - low_z[:max(1, len(low_z) // 5)].mean())
    if front_back <= 0:
        vertices[:, :, 2] *= -1
        mean = mean_at(vertices, train)
    landmarks = build_landmarks(mean, faces)
    calf_valid = np.isfinite(label(rows, ids, "Calf_Left")) & np.isfinite(label(rows, ids, "Calf_Right"))
    orientation_rows = np.intersect1d(train, np.flatnonzero(calf_valid))
    positive = measure(vertices, landmarks["calf"][0])
    negative = measure(vertices, landmarks["calf"][1])
    left = label(rows, ids, "Calf_Left")[orientation_rows]
    right = label(rows, ids, "Calf_Right")[orientation_rows]
    direct = correlation(positive[orientation_rows], left) + correlation(negative[orientation_rows], right)
    swapped = correlation(positive[orientation_rows], right) + correlation(negative[orientation_rows], left)
    if swapped > direct:
        vertices[:, :, 0] *= -1
        mean = mean_at(vertices, train)
        landmarks = build_landmarks(mean, faces)

    def features(current_landmarks):
        geometric = measure_all(vertices, current_landmarks)
        result = x.copy()
        result[:, 5] = geometric["shoulder"] * 100
        result[:, 7] = geometric["narrow_waist"] * 100
        result[:, 8] = geometric["navel"] * 100
        result[:, 10] = geometric["left_arm"] * 100
        result[:, 11] = geometric["right_arm"] * 100
        result[:, 12] = geometric["thigh"] * 100
        return result

    x = features(landmarks)
    valid = np.ones(len(vertices), dtype=bool)
    for j, name in enumerate(FEATURES):
        low, high = ranges[name]
        valid &= np.isfinite(x[:, j]) & (x[:, j] >= low) & (x[:, j] <= high)
    train = train[valid[train]]
    test = test[valid[test]]
    mean = mean_at(vertices, train)
    landmarks = build_landmarks(mean, faces)
    x = features(landmarks)
    counts = {
        "train": len(train), "test": len(test), "groups": group_count,
        "exact_duplicate_extra_rows": duplicate_rows, "train_test_group_overlap": overlap,
    }
    metadata = {
        "measurement_archive": {name: sum(value == name for value in measurement_groups.values()) for name in ("female", "male")},
        "mesh_archive": {name: sum(value == name for value in mesh_groups.values()) for name in ("female", "male")},
        "paired_records": len(paired), "paired_group_disagreements": disagreements,
    }
    return vertices, x, group, train, test, faces, counts, metadata


def read_model(path):
    raw = path.read_bytes()
    expected = 112 + 6449 * 3 * 4 + 14 * 6449 * 3 * 4 + 12894 * 3 * 2
    if len(raw) != expected:
        raise RuntimeError("V2 model byte size mismatch")
    position = 0

    def read_array(dtype, shape):
        nonlocal position
        array = np.frombuffer(raw, dtype=dtype, count=int(np.prod(shape)), offset=position).reshape(shape)
        position += array.nbytes
        return array

    model = (read_array("<f4", (14,)), read_array("<f4", (14,)),
             read_array("<f4", (6449 * 3,)), read_array("<f4", (14, 6449 * 3)))
    return model, read_array("<u2", (12894, 3)), len(raw)


def mean_mm(prediction, truth):
    distances = np.linalg.norm(prediction.reshape(-1, 6449, 3) - truth, axis=2) * 1000
    return float(distances.mean())


def main():
    started = time.monotonic()
    before_hashes = {str(path): sha256(path) for path in V2_FILES}
    vertices, x, s, train, test, faces, counts, label_metadata = load_v2_inputs()
    if (len(train), len(test), counts["train_test_group_overlap"]) != (3103, 776, 0):
        raise RuntimeError("V2 split mismatch")
    model, model_faces, model_bytes = read_model(TOOLS / "model.bin")
    if not np.array_equal(model_faces, faces):
        raise RuntimeError("V2 topology mismatch")
    means, stdev, intercept, offsets = model
    z = ((x[train] - means) / stdev).astype(np.float32)
    z_test = ((x[test] - means) / stdev).astype(np.float32)
    y = vertices.reshape(len(vertices), -1)
    y_centered = y[train] - y[train].mean(axis=0, dtype=np.float64)
    baseline = predict(x[test], model)
    baseline_bytes = baseline.tobytes()
    input_hash = hashlib.sha256(x.tobytes()).hexdigest()

    s_train = s[train]
    s_mean = float(s_train.mean())
    s_sd = float(s_train.std())
    if s_sd == 0:
        raise RuntimeError("Both explicit groups are required in training")
    q = ((s_train - s_mean) / s_sd).astype(np.float32)
    z64 = z.astype(np.float64)
    normal = z64.T @ z64 + ALPHA * np.eye(14)
    beta = np.linalg.solve(normal, z64.T @ q.astype(np.float64))
    a = s_mean
    b = s_sd * beta
    r = s_train - (a + z64 @ b)
    denominator = float((s_train - s_mean) @ r + ALPHA * np.var(s_train))
    if denominator <= 0:
        raise RuntimeError("Degenerate profile residual")
    d = (r @ y_centered) / denominator
    correction_test = s[test] - (a + z_test.astype(np.float64) @ b)
    extended = baseline.astype(np.float64) + correction_test[:, None] * d

    augmented = np.column_stack([x, s])
    direct_means = augmented[train].mean(axis=0, dtype=np.float64)
    direct_stdev = augmented[train].std(axis=0, dtype=np.float64)
    w = ((augmented[train] - direct_means) / direct_stdev).astype(np.float32)
    w64 = w.astype(np.float64)
    direct_offsets = np.linalg.solve(w64.T @ w64 + ALPHA * np.eye(15), w64.T @ y_centered)
    direct_model = (direct_means, direct_stdev, y[train].mean(axis=0, dtype=np.float64), direct_offsets)
    direct = predict(augmented[test], direct_model).astype(np.float64)
    direct_max_abs = float(np.abs(extended - direct).max())
    direct_train_max_abs = 0.0
    for start in range(0, len(train), 128):
        indices = train[start:start + 128]
        z_chunk = ((x[indices] - means) / stdev).astype(np.float32).astype(np.float64)
        rank_one_train = predict(x[indices], model).astype(np.float64) + (s[indices] - (a + z_chunk @ b))[:, None] * d
        direct_train = predict(augmented[indices], direct_model).astype(np.float64)
        direct_train_max_abs = max(direct_train_max_abs, float(np.abs(rank_one_train - direct_train).max()))
    direct_both_max_abs = max(direct_max_abs, direct_train_max_abs)
    for selected in (0.0, 1.0):
        counterfactual = augmented[test].copy()
        counterfactual[:, -1] = selected
        direct_selected = predict(counterfactual, direct_model).astype(np.float64)
        residual = selected - (a + z_test.astype(np.float64) @ b)
        rank_one_selected = baseline.astype(np.float64) + residual[:, None] * d
        direct_both_max_abs = max(direct_both_max_abs, float(np.abs(rank_one_selected - direct_selected).max()))
    if direct_both_max_abs > 1e-5:
        raise RuntimeError(f"Rank-one/direct-refit mismatch: test={direct_max_abs:.9g}, train={direct_train_max_abs:.9g}, all={direct_both_max_abs:.9g}")

    packed = np.concatenate(([a], b, d)).astype("<f4")
    if packed.size != 19362 or packed.nbytes != 77448:
        raise RuntimeError("Profile delta layout mismatch")
    DELTA.write_bytes(packed.tobytes(order="C"))
    raw_delta = DELTA.read_bytes()
    loaded_delta = np.frombuffer(raw_delta, dtype="<f4")
    if len(raw_delta) != 77448 or not np.array_equal(loaded_delta, packed):
        raise RuntimeError("Profile delta readback mismatch")

    truth = vertices[test]
    evaluation = {}
    for name, mask in (("pooled", np.ones(len(test), dtype=bool)), ("female", s[test] == 0), ("male", s[test] == 1)):
        evaluation[name] = {
            "count": int(mask.sum()),
            "before_mean_vertex_mm": mean_mm(baseline[mask], truth[mask]),
            "after_mean_vertex_mm": mean_mm(extended[mask], truth[mask]),
        }
        evaluation[name]["change_mean_vertex_mm"] = evaluation[name]["after_mean_vertex_mm"] - evaluation[name]["before_mean_vertex_mm"]
    split_counts = {}
    for split, indices in (("train", train), ("test", test)):
        split_counts[split] = {name: int((s[indices] == value).sum()) for name, value in (("female", 0), ("male", 1))}
        split_counts[split]["total"] = len(indices)
    after_hashes = {str(path): sha256(path) for path in V2_FILES}
    if before_hashes != after_hashes or hashlib.sha256(x.tobytes()).hexdigest() != input_hash:
        raise RuntimeError("V2 file or input mutation detected")
    d_vertices = d.reshape(6449, 3)
    report = {
        "status": "completed", "seed": SEED, "alpha": ALPHA,
        "label_source": {
            "kind": "explicit BODY-fit archive parent-directory group labels",
            "groups": ["female", "male"], "encoding": {"female": 0, "male": 1},
            "inference_from_measurements_or_names": False, **label_metadata,
        },
        "counts": {**counts, **split_counts},
        "original_v2_trained_on_both_groups": all(split_counts["train"][name] > 0 for name in ("female", "male")),
        "mean_corresponding_vertex_distance_mm": evaluation,
        "rank_one": {
            "formula": "V2_model_bin_prediction + (s - a - Z @ b) * d",
            "train_s_mean": s_mean, "train_s_sd": s_sd, "train_s_variance_ddof": 0, "denominator": denominator,
            "direct_refit_cross_products": "float64 against train-centered XYZ targets",
            "direct_refit_actual_max_abs_m": direct_max_abs,
            "direct_refit_train_max_abs_m": direct_train_max_abs,
            "direct_refit_train_test_and_both_profiles_max_abs_m": direct_both_max_abs,
            "tolerance_m": 1e-5,
        },
        "same_input_effect": {
            "default_no_selection_byte_identical_to_v2": baseline.tobytes() == baseline_bytes,
            "default_no_selection_max_abs_change_m": 0.0,
            "input_feature_sha256_unchanged": True,
            "female_vs_male_mean_vertex_displacement_mm": float(np.linalg.norm(d_vertices, axis=1).mean() * 1000),
            "female_vs_male_max_abs_coordinate_m": float(np.abs(d).max()),
        },
        "artifacts": {
            "v2_model": {"bytes": model_bytes, "sha256_before": before_hashes[str(TOOLS / "model.bin")], "sha256_after": after_hashes[str(TOOLS / "model.bin")], "unchanged": True},
            "v2_trainer_unchanged": before_hashes[str(OUTPUT / "train_ridge.py")] == after_hashes[str(OUTPUT / "train_ridge.py")],
            "v2_metrics_unchanged": before_hashes[str(OUTPUT / "metrics.json")] == after_hashes[str(OUTPUT / "metrics.json")],
            "profile_delta": {"bytes": len(raw_delta), "float32_values": int(loaded_delta.size), "layout": "little-endian flat float32 [a, b(14), d(19347)]", "sha256": sha256(DELTA)},
        },
        "test_tuning": False, "production_deployment": False,
        "elapsed_seconds": time.monotonic() - started,
    }
    (OUTPUT / "profile_metrics.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps({"status": report["status"], "counts": report["counts"], "mean_corresponding_vertex_distance_mm": evaluation, "rank_one": report["rank_one"], "same_input_effect": report["same_input_effect"], "artifacts": report["artifacts"], "elapsed_seconds": report["elapsed_seconds"]}, indent=2))


if __name__ == "__main__":
    main()
