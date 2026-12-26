# BODY-fit ridge experiment

Local research only. No app integration, images, demographics, or person-level outputs. Raw data, caches, and the exported model stay in ignored `.tools/bodylab`; NOMO data and derived weights must not be redistributed.

## Data and runtime

- Zenodo BODY-fit record 5172126, `bodymeasurement_mat.zip` (MD5 `5c1b576d9841ce5e31862bf13ef3c3fe`) and `caesar6449v_nicp_fits.zip` (MD5 `8767acb5c0ae7a57ab1a92a58e8cb870`).
- 4,132 same-ID mesh/measurement pairs; all meshes have 6,449 vertices and 12,894 shared-topology triangles. Labels are mm; cached OBJ coordinates are m.
- Python 3.13.3, numpy 2.2.6, scipy 1.16.0. No added dependencies. ANSUR II was audited only as a fallback and is not used here.

## Reproduce

From the workspace root in Git Bash:

```bash
python research/bodylab/cache_meshes.py --start 0 --count 1040
python research/bodylab/cache_meshes.py --start 1040 --count 1040
python research/bodylab/cache_meshes.py --start 2080 --count 1040
python research/bodylab/cache_meshes.py --start 3120 --count 1012
PYTHONDONTWRITEBYTECODE=1 python research/bodylab/train_ridge.py
python research/bodylab/validate_model.py
```

The loader skips valid existing shards. The trainer uses seed 42, fixed ridge alpha 20, two BLAS threads by default, and no test-based model selection. It writes `research/bodylab/metrics.json` and `.tools/bodylab/model.bin`; independent binary checks write `validation.json`.

## Features and leakage controls

Input order: height, weight proxy, neck, wrist, ankle, shoulder girth, chest, narrow waist, navel abdomen, maximum hips, left upper arm, right upper arm, thigh 10 cm above knee, calf. Height and all girths are cm; weight proxy is kg only by an assumed density of 1 kg/L.

Tailor fields supply height (`Head_Top_Height`), neck base, wrist, ankle, chest (`BUST_Circ` or `CHEST_Circ`), hip, and calf. Closed oriented mesh volume supplies the weight proxy. Calibrated train-mean cuts supply shoulder (1.29 m), narrow waist (1.10 m, |X|<0.19), navel (1.01 m, |X|<0.21), upper arms (1.16 m, |X|>0.175), and thigh (0.58 m by X sign). Chest uses 1.21 m and |X|<0.17; hips use 0.82 m and |X|<0.25. Remeasurement loops use neck 1.46 m, wrists 0.92 m and |X|>0.26, ankles 0.11 m, and calves 0.35 m. Each limb selects one complete connected loop. Fixed hulls are measured in their train-mean local PCA plane, avoiding 3D zigzag inflation. Legacy trouser-waist validity only preserves the original cohort; it is not the navel input.

Fixed physical ranges and mesh/label height agreement remove corrupt or grossly implausible records before training. Splitting is 80/20 by person key, with exact float32 vertex-hash duplicates kept in the same group. Splitting precedes train-mean landmarks and standardization. Rigid X/Z pelvis centering and Y floor normalization are per-mesh; existing registration supplies yaw. Train-mean evidence checks +Z front, and training-side left/right calf labels check +X subject-left.

## Model and evaluation

Ridge targets are all aligned 6,449 XYZ positions in meters, with train-only feature means/stdev and target intercept. The identical held-out set evaluates the 14-input model, all other 13 inputs without weight proxy, height+volume-proxy baseline, and height-only baseline. Vertex error is Euclidean distance in mm; pooled mean equals mean per-person mean because all meshes have the same vertex count. Median and P90 summarize per-person mean errors. V1 is preserved as `metrics_v1.json` and `.tools/bodylab/model_v1.bin`.

`model.bin` has no header and contains little-endian float32 `means[14]`, `stdev[14]`, `intercept[19347]`, feature-major `offsets[14,19347]`, then zero-based little-endian uint16 `faces[12894,3]`. Expected size: 1,238,296 bytes.

Mesh-derived test inputs are oracle geometric proxies, not evidence that equivalent tape measurements or measured weight will be available at deployment. Proxy-overlapping remeasurement MAE is consistency diagnostics, not independent accuracy. `BUST_Circ` and `CHEST_Circ` may encode different anatomical conventions, although no schema/sex indicator is supplied to ridge. Landmark flags in `metrics.json` expose large geometric-versus-tailor definition disagreements. Pose variation, proxy weight density, horizontal girth approximation, and unverified near-duplicate rescans remain limitations.

## Compact model and Android numeric benchmark

`pack_tiny.py` reads V2 `model.bin` (SHA-256 `d5b810ef256f2009225fc0344f03e13276277428f5e3bc328d4932650484f884`) and writes `.tools/bodylab/tiny.bin` (387,084 bytes, SHA-256 `ba0b2f648934be0d036001195a58d0c06b0e65ee34c6cc6d2f8e4decf63a7c9f`). Layout offsets are means 0, stdev 56, scales 112, int16 intercept 168, int8 feature-major coefficients 38,862, uint16 faces 309,720, end 387,084. There is no header or padding. `tiny_metrics.json` records the layout and clearly labeled 1,024-vector synthetic ±1.5 SD quantization stress results.

`android_tiny_benchmark.cpp` was compiled with the local Android24 x86_64 NDK clang++ using `-O3 -std=c++17 -static-libstdc++`. The hidden read-only `pulse_quest_smoke` emulator ran on emulator-5558 with 2,048 MB RAM and no window/audio/snapshot. Only that new session was killed after pulling results. `android_metrics.json` records compile, launch, benchmark, pull and kill exit codes (all zero), hashes, 30 warmup and 500 timed calls per model, and Python comparisons on a fixed synthetic nonmean 14-float input. No rendering was performed.

The practical seven-input benchmark in `metrics.json` is `tailor_only_7_real_labels`: height, neck, wrist, ankle, chest, hips and calf only. Missing/invalid labels are excluded by the existing cohort filters. It uses the unchanged split and alpha and has no volume or mesh-loop input.

`shape_lab_smoke.js` checks the existing `.tools/bodylab/shape-lab.html` JavaScript using a small Node DOM/canvas stub. `shape_lab_smoke.json` records syntax, 14 control pairs, preset and slider changes, 90-degree side selection, finite geometry and the unchanged HTML hash. It is not a visual test.
