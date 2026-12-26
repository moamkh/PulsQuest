import hashlib
import json
import os
import sys
import time
from pathlib import Path

os.environ.setdefault("OMP_NUM_THREADS", "2")
os.environ.setdefault("OPENBLAS_NUM_THREADS", "2")
os.environ.setdefault("MKL_NUM_THREADS", "2")
sys.dont_write_bytecode = True

import numpy as np

from data import ROOT, TOOLS, load_labels, load_meshes, mean_at, volumes
from geometry import build_landmarks, landmark_metadata, measure, measure_all

FEATURES = [
    "height", "weight_proxy", "neck", "wrist", "ankle", "shoulder", "chest",
    "narrow_waist", "navel", "hips", "left_arm", "right_arm", "thigh", "calf",
]
OUTPUT = ROOT / "research" / "bodylab"
SEED = 42
ALPHA = 20.0


def label(rows, ids, field):
    return np.asarray([rows[key].get(field, np.nan) for key in ids], dtype=np.float64)


def basic_inputs(rows, ids, volume):
    chest = np.where(np.isfinite(label(rows, ids, "BUST_Circ")), label(rows, ids, "BUST_Circ"), label(rows, ids, "CHEST_Circ"))
    return np.column_stack([
        label(rows, ids, "Head_Top_Height") / 10,
        volume,
        label(rows, ids, "NeckBase_Circ") / 10,
        label(rows, ids, "Wrist_Circ") / 10,
        label(rows, ids, "Ankle_Circ") / 10,
        np.zeros(len(ids)),
        chest / 10,
        np.zeros(len(ids)),
        label(rows, ids, "TrouserWAIST_Circ") / 10,
        label(rows, ids, "HIP_Circ") / 10,
        np.zeros(len(ids)), np.zeros(len(ids)), np.zeros(len(ids)),
        label(rows, ids, "Calf_Circ") / 10,
    ])


def split_groups(ids, hashes):
    counts = {key: hashes.count(key) for key in set(hashes)}
    groups = [f"duplicate:{h}" if counts[h] > 1 else f"person:{key}" for key, h in zip(ids, hashes)]
    unique = sorted(set(groups))
    np.random.default_rng(SEED).shuffle(unique)
    test_groups = set(unique[:int(round(len(unique) * 0.2))])
    test = np.asarray([i for i, group in enumerate(groups) if group in test_groups], dtype=np.int32)
    train = np.asarray([i for i, group in enumerate(groups) if group not in test_groups], dtype=np.int32)
    overlap = len({groups[i] for i in train} & {groups[i] for i in test})
    if overlap:
        raise RuntimeError("Group leakage detected")
    return train, test, len(unique), sum(counts[h] - 1 for h in counts if counts[h] > 1), overlap


def fit(x, y):
    means = x.mean(axis=0, dtype=np.float64)
    stdev = x.std(axis=0, dtype=np.float64)
    if np.any(stdev < 1e-8):
        raise RuntimeError("Constant training feature")
    z = ((x - means) / stdev).astype(np.float32)
    intercept = y.mean(axis=0, dtype=np.float64)
    xtx = z.T.astype(np.float64) @ z.astype(np.float64)
    xty = z.T @ y
    offsets = np.linalg.solve(xtx + ALPHA * np.eye(x.shape[1]), xty.astype(np.float64))
    return means, stdev, intercept, offsets


def predict(x, model):
    means, stdev, intercept, offsets = model
    return (((x - means) / stdev).astype(np.float32) @ offsets.astype(np.float32) + intercept.astype(np.float32)).astype(np.float32)


def error_metrics(prediction, truth):
    distances = np.linalg.norm(prediction.reshape(-1, 6449, 3) - truth, axis=2) * 1000
    per_person = distances.mean(axis=1)
    return {
        "mean_vertex_mm": float(distances.mean()),
        "median_per_person_mean_mm": float(np.median(per_person)),
        "p90_per_person_mean_mm": float(np.percentile(per_person, 90)),
        "test_people": len(per_person),
    }


def correlation(a, b):
    if len(a) < 10 or np.std(a) == 0 or np.std(b) == 0:
        return 0.0
    return float(np.corrcoef(a, b)[0, 1])


def main():
    started = time.monotonic()
    vertices, ids, hashes, faces = load_meshes()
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
            criterion = "cohort_legacy_trouser_waist_validity" if name == "navel" else f"label_{name}"
            criteria[criterion] = np.isfinite(x[:, j]) & (x[:, j] >= low) & (x[:, j] <= high)
    usable = np.logical_and.reduce(list(criteria.values()))
    filter_counts = {name: int((~ok).sum()) for name, ok in criteria.items()}
    vertices = vertices[usable].copy()
    original_ids = ids
    ids = [ids[i] for i in np.flatnonzero(usable)]
    hashes = [hashes[i] for i in np.flatnonzero(usable)]
    x, volume = x[usable], volume[usable]
    train, test, group_count, duplicate_rows, group_overlap = split_groups(ids, hashes)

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
    z_flipped = front_back <= 0
    if z_flipped:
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
    x_flipped = swapped > direct
    if x_flipped:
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
        geometric["height"] = np.ptp(vertices, axis=1)[:, 1] * 100
        geometric["weight_proxy"] = volume
        return result, geometric

    x, geometric = features(landmarks)
    valid = np.ones(len(vertices), dtype=bool)
    for j, name in enumerate(FEATURES):
        low, high = ranges[name]
        valid &= np.isfinite(x[:, j]) & (x[:, j] >= low) & (x[:, j] <= high)
    pre_filter_train_count, pre_filter_test_count = len(train), len(test)
    train = train[valid[train]]
    test = test[valid[test]]
    mean = mean_at(vertices, train)
    landmarks = build_landmarks(mean, faces)
    x, geometric = features(landmarks)

    y = vertices.reshape(len(vertices), -1)
    model = fit(x[train], y[train])
    no_weight_columns = [0] + list(range(2, 14))
    tailor_only_columns = [0, 2, 3, 4, 6, 9, 13]
    model_tailor_only = fit(x[train][:, tailor_only_columns], y[train])
    model_no_weight = fit(x[train][:, no_weight_columns], y[train])
    baseline_hw = fit(x[train][:, :2], y[train])
    baseline_h = fit(x[train][:, :1], y[train])
    truth = vertices[test]
    prediction = predict(x[test], model).reshape(-1, 6449, 3)
    metrics = {
        "full_14": error_metrics(prediction, truth),
        "tailor_only_7_real_labels": error_metrics(predict(x[test][:, tailor_only_columns], model_tailor_only), truth),
        "full_13_no_weight_proxy": error_metrics(predict(x[test][:, no_weight_columns], model_no_weight), truth),
        "baseline_height_weight": error_metrics(predict(x[test][:, :2], baseline_hw), truth),
        "baseline_height": error_metrics(predict(x[test][:, :1], baseline_h), truth),
    }
    noisy = x[test].copy()
    noisy[:, [0] + list(range(2, 14))] += np.random.default_rng(SEED + 1).uniform(-0.5, 0.5, (len(test), 13))
    metrics["full_14_plus_uniform_minus0.5_plus0.5cm_noise"] = error_metrics(predict(noisy, model), truth)

    predicted_geometric = measure_all(prediction, landmarks)
    predicted_geometric["height"] = np.ptp(prediction, axis=1)[:, 1] * 100
    predicted_geometric["weight_proxy"] = volumes(prediction, faces) * 1000

    def feature_matrix(values):
        return np.column_stack([values[name] if name == "weight_proxy" else values[name] * (1 if name == "height" else 100) for name in FEATURES])

    predicted_features = feature_matrix(predicted_geometric)
    true_features = feature_matrix(geometric)[test]
    input_mae = np.abs(predicted_features - x[test]).mean(axis=0)
    remeasure_mae = np.abs(predicted_features - true_features).mean(axis=0)

    means, stdev, intercept, offsets = model
    model_path = TOOLS / "model.bin"
    with model_path.open("wb") as stream:
        for array in (means, stdev, intercept, offsets):
            stream.write(np.asarray(array, dtype="<f4", order="C").tobytes(order="C"))
        stream.write(np.asarray(faces, dtype="<u2", order="C").tobytes(order="C"))
    expected_size = 112 + 6449 * 3 * 4 + 14 * 6449 * 3 * 4 + len(faces) * 3 * 2
    raw = model_path.read_bytes()
    if len(raw) != expected_size:
        raise RuntimeError("Model byte size mismatch")
    position = 0

    def read_array(dtype, shape):
        nonlocal position
        array = np.frombuffer(raw, dtype=dtype, count=int(np.prod(shape)), offset=position).reshape(shape)
        position += array.nbytes
        return array

    loaded = (
        read_array("<f4", (14,)), read_array("<f4", (14,)),
        read_array("<f4", (6449 * 3,)), read_array("<f4", (14, 6449 * 3)),
    )
    loaded_faces = read_array("<u2", (12894, 3))
    reconstruction = predict(x[test], loaded)
    reconstruction_error = float(np.abs(reconstruction - prediction.reshape(len(test), -1)).max())
    if reconstruction_error > 1e-6 or not np.array_equal(loaded_faces, faces):
        raise RuntimeError("Model reconstruction failed")
    timed = time.perf_counter()
    for _ in range(200):
        predict(x[test[:1]], loaded)
    single_ms = (time.perf_counter() - timed) * 1000 / 200
    timed = time.perf_counter()
    for _ in range(20):
        predict(x[test], loaded)
    batch_ms = (time.perf_counter() - timed) * 1000 / 20

    distributions = {}
    for split_name, indices in (("train", train), ("test", test)):
        distributions[split_name] = {
            name: {"min": float(x[indices, j].min()), "median": float(np.median(x[indices, j])), "max": float(x[indices, j].max())}
            for j, name in enumerate(FEATURES)
        }
    landmark_flags = {}
    for name in ("neck", "wrist", "ankle", "chest", "navel", "hips", "calf"):
        geometric_mean = float(geometric[name][train].mean() * 100)
        input_mean = float(x[train, FEATURES.index(name)].mean())
        landmark_flags[name] = {
            "train_geometric_mean_cm": geometric_mean, "train_input_mean_cm": input_mean,
            "difference_cm": geometric_mean - input_mean,
            "flag_abs_difference_gt_5cm": bool(abs(geometric_mean - input_mean) > 5),
        }
    edges = np.sort(np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]]), axis=1)
    _, edge_counts = np.unique(edges, axis=0, return_counts=True)
    report = {
        "status": "completed", "seed": SEED, "alpha": ALPHA,
        "feature_order": FEATURES,
        "feature_units": ["cm", "kg_volume_proxy"] + ["cm"] * 12,
        "feature_sources": {
            "tailor": ["height", "neck", "wrist", "ankle", "chest", "hips", "calf"],
            "train_mean_surface_proxy": ["shoulder", "narrow_waist", "navel", "left_arm", "right_arm", "thigh"],
            "enclosed_volume_proxy_not_measured": ["weight_proxy"],
        },
        "counts": {
            "archive_meshes": len(original_ids), "basic_usable": len(vertices),
            "pre_geometric_filter_train": pre_filter_train_count,
            "pre_geometric_filter_test": pre_filter_test_count,
            "train": len(train), "test": len(test), "groups": group_count,
            "exact_duplicate_extra_rows": duplicate_rows, "train_test_group_overlap": group_overlap,
            "basic_filter_exclusions": filter_counts,
            "geometric_filter_train_exclusions": pre_filter_train_count - len(train),
            "geometric_filter_test_exclusions": pre_filter_test_count - len(test),
        },
        "orientation": {
            "units": "meters", "y_up_floor_zero": True, "z_front_mean_evidence_m": front_back,
            "z_flipped": z_flipped, "x_subject_left_flipped": x_flipped,
            "calf_orientation_training_rows": len(orientation_rows),
            "direct_correlation_sum": direct, "swapped_correlation_sum": swapped,
            "yaw": "existing registration; no per-person rotation",
        },
        "train_feature_means": dict(zip(FEATURES, means.tolist())),
        "train_feature_stdev": dict(zip(FEATURES, stdev.tolist())),
        "feature_distributions": distributions,
        "landmark_definition_flags": landmark_flags,
        "evaluation_caveats": {
            "proxy_overlapping_inputs": ["weight_proxy", "shoulder", "narrow_waist", "navel", "left_arm", "right_arm", "thigh"],
            "independent_tailor_inputs": ["height", "neck", "wrist", "ankle", "chest", "hips", "calf"],
            "proxy_note": "Mesh-derived test inputs are oracle geometric proxies; their remeasurement MAE is consistency, not independent deployable accuracy.",
            "chest_note": "BUST_Circ and CHEST_Circ come from different source schemas and may not be identical anatomical definitions; no schema/sex indicator is supplied to the model.",
            "weight_note": "Weight is abs(closed signed triangle volume) * 1000 L at assumed 1 kg/L; it is not measured body weight.",
            "alpha_note": "Alpha 20 was fixed a priori; no test-based alpha or feature selection.",
            "cohort_note": "Legacy TrouserWAIST validity is retained only to preserve the v1 cohort and split; navel input is the calibrated y=1.01m geometric proxy.",
            "tailor_only_note": "The seven-input practical baseline uses only Head_Top_Height, NeckBase_Circ, Wrist_Circ, Ankle_Circ, BUST_Circ/CHEST_Circ, HIP_Circ and Calf_Circ. It has no volume or mesh-loop inputs and uses the unchanged split and alpha.",
            "mean_note": "Every person has 6449 vertices, so pooled-vertex mean equals mean of per-person mean errors.",
            "near_duplicate_note": "Exact float32 vertex hashes and person keys were grouped; near-duplicate rescans were not available for verification.",
        },
        "test_vertex_errors": metrics,
        "predicted_remeasurement_vs_input_mae": dict(zip(FEATURES, input_mae.tolist())),
        "predicted_vs_test_mesh_remeasurement_mae": dict(zip(FEATURES, remeasure_mae.tolist())),
        "landmarks": landmark_metadata(landmarks),
        "topology": {
            "vertices": 6449, "triangles": len(faces), "closed_two_triangles_per_edge": bool(np.all(edge_counts == 2)),
            "euler_characteristic": int(6449 - len(edge_counts) + len(faces)),
            "faces_zero_based_uint16": True,
        },
        "model": {
            "path": str(model_path), "bytes": len(raw), "expected_bytes": expected_size,
            "sha256": hashlib.sha256(raw).hexdigest(),
            "format": "little-endian float32 means[14], stdev[14], intercept[19347], offsets[14,19347]; uint16 faces[12894,3]",
            "reconstruction_max_abs_m": reconstruction_error,
            "single_call_mean_ms_200_runs": single_ms, "test_batch_mean_ms_20_runs": batch_ms,
        },
        "elapsed_seconds": time.monotonic() - started,
    }
    (OUTPUT / "metrics.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps({"status": report["status"], "counts": report["counts"], "errors": metrics, "model": report["model"], "elapsed_seconds": report["elapsed_seconds"]}, indent=2))


if __name__ == "__main__":
    main()
