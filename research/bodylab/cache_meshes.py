import argparse
import hashlib
import json
import time
import zipfile
from pathlib import Path, PurePosixPath

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
ARCHIVE = ROOT / ".tools" / "bodylab" / "caesar6449v_nicp_fits.zip"
CACHE = ROOT / ".tools" / "bodylab" / "mesh_cache"


def parse_obj(raw, read_faces):
    vertex_lines = []
    face_lines = []
    for line in raw.splitlines():
        if line.startswith(b"v "):
            vertex_lines.append(line)
        elif read_faces and line.startswith(b"f "):
            face_lines.append(line)
    vertices = np.loadtxt(vertex_lines, usecols=(1, 2, 3), dtype=np.float32)
    faces = None
    if read_faces:
        faces = np.asarray(
            [[int(token.split(b"/", 1)[0]) - 1 for token in line.split()[1:]] for line in face_lines],
            dtype=np.uint16,
        )
    return vertices, faces


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--start", type=int, required=True)
    parser.add_argument("--count", type=int, required=True)
    args = parser.parse_args()
    if args.start < 0 or args.count <= 0 or args.count > 1100:
        raise ValueError("Require start >= 0 and 1 <= count <= 1100")
    CACHE.mkdir(parents=True, exist_ok=True)
    destination = CACHE / f"shard_{args.start:05d}_{args.count:04d}.npz"
    if destination.exists():
        with np.load(destination, allow_pickle=False) as cached:
            print(json.dumps({"cache": str(destination), "rows": len(cached["ids"]), "status": "already_present"}))
            return
    started = time.monotonic()
    with zipfile.ZipFile(ARCHIVE) as archive:
        infos = [i for i in archive.infolist() if i.filename.lower().endswith(".obj")]
        selected = infos[args.start:args.start + args.count]
        if len(selected) != args.count:
            raise ValueError("Requested range exceeds archive")
        vertices = np.empty((len(selected), 6449, 3), dtype=np.float32)
        ids = []
        hashes = []
        faces = None
        for row, info in enumerate(selected):
            parsed, parsed_faces = parse_obj(archive.read(info), faces is None)
            if parsed.shape != (6449, 3) or not np.isfinite(parsed).all():
                raise ValueError("Invalid cached mesh shape or coordinates")
            vertices[row] = parsed
            ids.append(PurePosixPath(info.filename).stem)
            hashes.append(hashlib.sha256(parsed.tobytes()).hexdigest())
            if parsed_faces is not None:
                faces = parsed_faces
        np.savez(
            destination,
            vertices=vertices,
            ids=np.asarray(ids, dtype="U64"),
            hashes=np.asarray(hashes, dtype="U64"),
            faces=faces,
        )
    print(json.dumps({
        "cache": str(destination),
        "rows": len(selected),
        "vertex_count": 6449,
        "triangle_count": int(len(faces)),
        "elapsed_seconds": round(time.monotonic() - started, 3),
        "status": "written",
    }))


if __name__ == "__main__":
    main()
