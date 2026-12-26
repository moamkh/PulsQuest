import io
import zipfile
from pathlib import Path, PurePosixPath

import numpy as np
from scipy.io import loadmat

ROOT = Path(__file__).resolve().parents[2]
TOOLS = ROOT / ".tools" / "bodylab"


def load_meshes():
    files = sorted((TOOLS / "mesh_cache").glob("shard_*.npz"))
    if len(files) != 4:
        raise RuntimeError("Expected four mesh cache shards")
    vertices, ids, hashes, faces = [], [], [], None
    for path in files:
        with np.load(path, allow_pickle=False) as data:
            vertices.append(data["vertices"])
            ids.extend(data["ids"].tolist())
            hashes.extend(data["hashes"].tolist())
            if faces is None:
                faces = data["faces"]
    result = np.concatenate(vertices)
    if result.shape != (4132, 6449, 3) or faces.shape != (12894, 3):
        raise RuntimeError("Unexpected cache shape")
    return result, ids, hashes, faces


def load_labels(ids):
    wanted = set(ids)
    values = {key: {} for key in ids}
    with zipfile.ZipFile(TOOLS / "bodymeasurement_mat.zip") as archive:
        for info in archive.infolist():
            key = PurePosixPath(info.filename).stem
            if not info.filename.endswith(".mat") or key not in wanted:
                continue
            struct = loadmat(io.BytesIO(archive.read(info)))["s"]
            for field in struct.dtype.names:
                array = struct[field][0, 0]
                values[key][field] = float(array.reshape(-1)[0])
    if any(len(row) == 0 for row in values.values()):
        raise RuntimeError("Missing measurement pair")
    return values


def volumes(vertices, faces, chunk=64):
    result = np.empty(len(vertices), dtype=np.float64)
    for start in range(0, len(vertices), chunk):
        block = vertices[start:start + chunk]
        a, b, c = (block[:, faces[:, j], :] for j in range(3))
        result[start:start + len(block)] = np.abs(np.einsum("nfi,nfi->nf", a, np.cross(b, c)).sum(axis=1) / 6)
    return result


def mean_at(vertices, indices, chunk=128):
    total = np.zeros((6449, 3), dtype=np.float64)
    for start in range(0, len(indices), chunk):
        total += vertices[indices[start:start + chunk]].sum(axis=0, dtype=np.float64)
    return (total / len(indices)).astype(np.float32)
