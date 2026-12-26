# Pulse Quest optional profile research

Research only. The V2 trainer, `model.bin`, metrics, app/UI, assets, and production behavior are unchanged. There is no deployment or automated profile inference.

## Current baseline and selection

- **Measurements only (default):** use the existing V2 prediction from `.tools/bodylab/model.bin` unchanged. No selection has exactly zero prediction change.
- **Female / Male profile:** an explicit user selection supplies only `s=0` or `s=1`. The original 14 measurements and their order, units, scaling, and values are preserved; no measurement, name, mesh, or anatomy heuristic infers a profile.
- The optional rank-one update is `V2 + (s - a - Z @ b) * d`, with train-only standardization, centered train XYZ targets, seed 42, and ridge alpha 20. It is algebraically equivalent to adding a standardized 15th field with an unpenalized intercept.

## Provenance and leakage controls

BODY-fit labels come exclusively from explicit `female`/`male` parent-directory dataset groups in the measurement and fitted-mesh archives. All 4,132 paired records agree across archives; no conflicts or unexpected labels were found. Counts are aggregate only.

The exact V2 split has 3,103 train records (1,974 female; 1,129 male) and 776 held-out records (486 female; 290 male), with 3,875 groups and zero train/test group overlap. Thus the original V2 model trained on both recorded groups. The profile is a dataset proxy for recorded binary sex groups, not a claim about gender identity or individual anatomy.

## Held-out results

Mean corresponding-vertex Euclidean distance, lower is better:

| Group | Count | V2 before (mm) | Optional profile after (mm) | Change (mm) |
|---|---:|---:|---:|---:|
| Pooled | 776 | 23.7131 | 23.6126 | -0.1006 |
| Female | 486 | 22.7524 | 22.6745 | -0.0779 |
| Male | 290 | 25.3232 | 25.1847 | -0.1386 |

The direct standardized 15-feature refit used float64 cross-products against train-centered targets. Maximum absolute rank-one/refit disagreement across train, test, and both fixed profile selections was `9.488304952842697e-06 m`, below `1e-5 m`. No test-based tuning was performed.

For identical inputs, switching Female to Male changes mean corresponding-vertex position by `9.5720 mm`; leaving the default selected changes nothing. Input features remained byte-identical throughout fitting and evaluation.

## Artifact checks and limitations

`.tools/bodylab/profile_delta.bin` is ignored and contains exactly flat little-endian float32 `[a, b(14), d(19347)]`: 19,362 values, 77,448 bytes, SHA-256 `25c50f847817be90ec378cccf47530e117b911ef1815052450830d9de01ff211`. V2 `model.bin` remains 1,238,296 bytes with unchanged SHA-256 `d5b810ef256f2009225fc0344f03e13276277428f5e3bc328d4932650484f884`; trainer and V2 metrics hashes are also unchanged.

The average gain is small and is not production evidence. V2 already inherits oracle mesh-derived geometric proxies, an assumed-density volume proxy, differing BUST/CHEST source schemas, pose and girth-approximation limitations, and unverified near-duplicate rescans. The profile coefficient can partly absorb those schema differences. Evaluation is limited to this dataset and split.

Future research should address **region-specific tape-measurement corrections first**, then evaluate additional anatomy detail. Any production consideration requires separate validation and explicit approval.

Reproduce from the workspace root:

```bash
PYTHONDONTWRITEBYTECODE=1 python research/bodylab/profile_fit.py
```
