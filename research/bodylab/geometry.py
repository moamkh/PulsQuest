import numpy as np
from scipy.spatial import ConvexHull


def _area(points):
    x, y = points[:, 0], points[:, 1]
    return 0.5 * abs(np.dot(x, np.roll(y, 1)) - np.dot(y, np.roll(x, 1)))


def _plane(points):
    origin = points.mean(axis=0)
    _, _, axes = np.linalg.svd(points - origin, full_matrices=False)
    basis = axes[:2].T
    return (points - origin) @ basis, origin, basis


def _cut(mean, faces, height):
    ea = faces[:, [0, 1, 2]]
    eb = faces[:, [1, 2, 0]]
    ya, yb = mean[ea, 1], mean[eb, 1]
    crossing = ((ya < height) & (yb >= height)) | ((yb < height) & (ya >= height))
    fi, ei = np.nonzero(crossing)
    if len(fi) % 2 or np.any(np.bincount(fi, minlength=len(faces))[fi] != 2):
        raise ValueError("Degenerate transverse cut")
    a, b = ea[fi, ei], eb[fi, ei]
    weights = (height - mean[a, 1]) / (mean[b, 1] - mean[a, 1])
    nodes, adjacency = {}, []

    def node(edge):
        key = tuple(sorted((int(a[edge]), int(b[edge]))))
        if key not in nodes:
            nodes[key] = len(nodes)
            adjacency.append([])
        return nodes[key]

    face_nodes = np.asarray([node(j) for j in range(len(fi))], dtype=np.int32)
    for j in range(0, len(fi), 2):
        p, q = int(face_nodes[j]), int(face_nodes[j + 1])
        adjacency[p].append(q)
        adjacency[q].append(p)
    ordered = sorted(nodes, key=nodes.get)
    aa = np.asarray([p[0] for p in ordered], dtype=np.int32)
    bb = np.asarray([p[1] for p in ordered], dtype=np.int32)
    ww = np.empty(len(ordered), dtype=np.float64)
    for j in range(len(fi)):
        ww[face_nodes[j]] = weights[j]
    points = mean[aa] * (1 - ww[:, None]) + mean[bb] * ww[:, None]
    unseen, loops = set(range(len(points))), []
    while unseen:
        seed = unseen.pop()
        stack, component = [seed], [seed]
        while stack:
            for other in adjacency[stack.pop()]:
                if other in unseen:
                    unseen.remove(other)
                    component.append(other)
                    stack.append(other)
        loops.append(np.asarray(component, dtype=np.int32))
    return aa, bb, ww, points, loops


def make_landmark(mean, faces, height, mode, x_limit=None, x_min=None):
    a, b, w, points, loops = _cut(mean, faces, height)
    if mode == "all":
        selected = np.arange(len(points))
        center_x = float(points[:, 0].mean())
    else:
        candidates = []
        for loop in loops:
            center = points[loop].mean(axis=0)
            if mode == "left" and center[0] <= 0:
                continue
            if mode == "right" and center[0] >= 0:
                continue
            if mode == "torso" and x_limit is not None and abs(center[0]) >= x_limit:
                continue
            if mode in ("left", "right") and abs(center[0]) <= (x_min or 0.02):
                continue
            projected, _, _ = _plane(points[loop])
            hull = ConvexHull(projected)
            candidates.append((_area(projected[hull.vertices]), loop))
        if not candidates:
            raise ValueError(f"No complete {mode} loop at {height}")
        selected = max(candidates, key=lambda item: item[0])[1]
        center_x = float(points[selected, 0].mean())
    projected, origin, basis = _plane(points[selected])
    hull = ConvexHull(projected)
    definition = {
        "a": a[selected], "b": b[selected], "w": w[selected],
        "origin": origin, "basis": basis, "order": hull.vertices.astype(np.int32),
        "height": float(height), "mode": mode, "loop_count": len(loops),
        "x_limit": x_limit, "x_min": x_min, "selected_loop_points": len(selected),
        "selected_center_x": center_x,
    }
    definition["mean_girth"] = float(measure(mean[None], definition)[0])
    return definition


def measure(vertices, landmark):
    a, b, w = landmark["a"], landmark["b"], landmark["w"]
    points = vertices[:, a, :] * (1 - w)[None, :, None] + vertices[:, b, :] * w[None, :, None]
    projected = (points - landmark["origin"]) @ landmark["basis"]
    projected = projected[:, landmark["order"], :]
    return np.linalg.norm(projected - np.roll(projected, 1, axis=1), axis=2).sum(axis=1)


def build_landmarks(mean, faces):
    landmarks = {
        "neck": make_landmark(mean, faces, 1.46, "torso"),
        "shoulder": make_landmark(mean, faces, 1.29, "all"),
        "chest": make_landmark(mean, faces, 1.21, "torso", x_limit=0.17),
        "narrow_waist": make_landmark(mean, faces, 1.10, "torso", x_limit=0.19),
        "navel": make_landmark(mean, faces, 1.01, "torso", x_limit=0.21),
        "hips": make_landmark(mean, faces, 0.82, "torso", x_limit=0.25),
        "left_arm": make_landmark(mean, faces, 1.16, "left", x_min=0.175),
        "right_arm": make_landmark(mean, faces, 1.16, "right", x_min=0.175),
    }
    for name, height, x_min in (("wrist", 0.92, 0.26), ("ankle", 0.11, 0.02), ("thigh", 0.58, 0.02), ("calf", 0.35, 0.02)):
        landmarks[name] = (
            make_landmark(mean, faces, height, "left", x_min=x_min),
            make_landmark(mean, faces, height, "right", x_min=x_min),
        )
    landmarks["knee_height"] = 0.48
    return landmarks


def measure_all(vertices, landmarks):
    result = {}
    for name, landmark in landmarks.items():
        if name == "knee_height":
            continue
        if isinstance(landmark, tuple):
            result[name] = 0.5 * (measure(vertices, landmark[0]) + measure(vertices, landmark[1]))
        else:
            result[name] = measure(vertices, landmark)
    result["left_arm"] = measure(vertices, landmarks["left_arm"])
    result["right_arm"] = measure(vertices, landmarks["right_arm"])
    return result


def landmark_metadata(landmarks):
    result = {}
    for name, landmark in landmarks.items():
        if name == "knee_height":
            result[name] = {"height_m": float(landmark)}
            continue
        items = landmark if isinstance(landmark, tuple) else (landmark,)
        result[name] = [{
            "height_m": item["height"], "mode": item["mode"],
            "x_limit_m": item["x_limit"], "x_min_m": item["x_min"],
            "train_mean_girth_cm": round(item["mean_girth"] * 100, 4),
            "mean_loop_count": item["loop_count"],
            "selected_complete_loop_points": item["selected_loop_points"],
            "selected_center_x_m": round(item["selected_center_x"], 6),
            "hull_points": len(item["order"]), "perimeter_space": "train-mean PCA plane 2D",
        } for item in items]
    return result
