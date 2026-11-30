# Code

One R script, `kd_nsduh.R`, runs every part of the study. On a desktop it runs a small full version as is; on a Slurm cluster (Purdue Anvil) its settings come from environment variables set in `slurm/`.

| `KD_MODE` | What it does |
| --- | --- |
| `real` | Temporal hold-out analysis, 1,000 design-based (Rao-Wu) bootstrap reps, figures 1-2, and saves the learned true-risk functions (`truth_cache.rds`) for the simulation |
| `sim` | Plasmode simulation replications (one array task = 25 replications of one truth x prevalence cell) |
| `combine` | Summarizes all `sim_raw_*.csv` into `table5_simulation_summary.csv` and figures 3-4 |
| `full` | Desktop default: all of the above at small size |

## Run order on Anvil (GPU build)

1. `slurm/gpu_00_install_xgboost.sh` (login node, once): installs the CUDA build of xgboost for R.
2. `slurm/gpu_01_real.sh`: main real-data run (all 22 predictors).
3. `slurm/gpu_02_pilot.sh`: times 2 replications to set the array's time limit.
4. `slurm/gpu_03_sim.sh`: 120-task array (3 truths x 5 prevalences x 200 replications).
5. `slurm/04_combine.sh`: simulation summary and figures.
6. `slurm/gpu_05_noMDE.sh`: real-data run without the MDE predictor (`KD_INCLUDE_MDE=FALSE`).

`01_real.sh`, `02_pilot.sh` and `03_sim.sh` are the CPU-only versions of steps 2-4.

The script downloads the NSDUH 2021-2023 public-use file from SAMHSA on first run. Paths in the Slurm scripts (`/home/x-sbuaka/kd_nsduh`, `$SCRATCH`) are for Anvil; change them for another cluster.

## How the methods differ (from `run_methods()`)

Every student is a lasso logistic score (`cv.glmnet`, lambda.1se) fit with the NSDUH survey weights.

- `Student_hard`: fit to the 0/1 outcome (the plain lasso).
- `ClassWeights`, `Undersample`, `Oversample`: the usual imbalance fixes; `ClassWeights_recal` adds an intercept shift back to the training prevalence.
- `KD_<teacher>_T<t>`: fit to the teacher's cross-fitted, isotonic-calibrated probabilities, softened by temperature t.
- `SWCKD_<teacher>_T<t>`: the same student, plus the prior correction: an intercept shift so its weighted mean risk equals the weighted training prevalence. It therefore ranks people exactly like `KD_<teacher>_T<t>`.
