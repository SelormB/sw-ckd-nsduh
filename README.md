# SW-CKD on NSDUH: knowledge distillation vs class-imbalance corrections for a rare outcome

**Author:** Selorm Buaka, PhD Student, Applied Statistics and Research Methods, University of Northern Colorado ([ORCID 0009-0005-3991-4859](https://orcid.org/0009-0005-3991-4859))

This repository holds every result from a study that compares two ways of predicting a rare outcome: past-year suicide attempt among U.S. adults, from the National Survey on Drug Use and Health (NSDUH) 2021–2023. The two approaches are:

- **Knowledge distillation:** a tree-based teacher (random forest or boosted trees, cross-fitted by PSU and isotonic-calibrated) is compressed into a sparse, survey-weighted lasso logistic score. SW-CKD (survey-weighted, calibrated KD) adds a prior correction: an intercept shift that restores the weighted training prevalence after temperature softening.
- **Standard class-imbalance corrections:** class weights, undersampling and oversampling.

The study has two parts: a real-data analysis with a temporal split (train on 2021–2022, test on 2023), and a 3,000-replication plasmode simulation.

## Main findings

1. **The distilled student matches or beats its teacher on the real data.** At T = 1 it has AUROC 0.931 and AUPRC 0.095–0.106. That is significantly better than the random-forest teacher and all three imbalance corrections, and a tie with the boosted teacher on AUROC (difference −0.006, 95% CI −0.017 to +0.004).
2. **Imbalance corrections break calibration.** Class weights, undersampling and oversampling over-predict risk 40–60-fold (observed/expected 0.016–0.023), and their net benefit at 5× prevalence is −22 per 1,000. Recalibration fixes the risk level but not their lower discrimination.
3. **The gain is a rare-event effect.** In the simulation, the student beats the best teacher on AUPRC at 0.5% prevalence for all three true risk functions. It loses to the matching tree teacher at 5–10% prevalence (by up to 0.027 AUPRC).
4. **A temperature above 1 never helps.** Uncorrected KD at T = 1.5–2 underestimates risk 4–9-fold. The SW-CKD correction restores the risk level (O/E about 0.82), but it cannot change the ranking: KD and SW-CKD have identical AUROC and AUPRC at every temperature.
5. **Removing major depressive episode (MDE) as a predictor changes little.** Student AUROC goes from 0.931 to 0.930. Serious psychological distress absorbs most of the MDE signal: its odds ratio in the score rises from 7.45 to 12.94.

![Detection and calibration on the held-out year 2023](results/figures/fig2_detection_calibration_main.png)

![Simulation: AUPRC relative to the plain lasso](results/figures/fig4_simulation_auprc.png)

## Real-data results (test year 2023, main model)

The 95% confidence intervals come from 1,000 design-based bootstrap replicates (weight ANALWT2_C1, strata VESTR_C, PSU VEREP).

| Method | AUROC [95% CI] | AUPRC [95% CI] | O/E | Net benefit per 1,000 at 5× prevalence |
| --- | --- | --- | --- | --- |
| SW-CKD, RF teacher, T = 1 | 0.932 [0.912, 0.950] | 0.106 [0.073, 0.146] | 0.84 | 1.9 |
| SW-CKD, GBM teacher, T = 1 | 0.931 [0.913, 0.948] | 0.095 [0.065, 0.139] | 0.83 | 1.7 |
| Teacher, boosted trees | 0.925 [0.901, 0.947] | 0.092 [0.061, 0.129] | 0.84 | 1.8 |
| Teacher, random forest | 0.912 [0.878, 0.944] | 0.083 [0.057, 0.119] | 0.79 | 1.8 |
| Class weights + recalibration | 0.915 [0.889, 0.937] | 0.060 [0.044, 0.082] | 0.82 | 1.4 |
| Class weights | 0.915 [0.889, 0.937] | 0.060 [0.044, 0.082] | 0.02 | −22.2 |
| Oversampling | 0.914 [0.887, 0.939] | 0.060 [0.044, 0.081] | 0.02 | −22.2 |
| Undersampling | 0.901 [0.871, 0.928] | 0.057 [0.041, 0.078] | 0.02 | −22.2 |
| Plain lasso, 0/1 labels | 0.887 [0.855, 0.916] | 0.049 [0.036, 0.065] | 0.81 | 1.4 |

O/E is about 0.83 for every well-calibrated method, because attempt prevalence fell from 0.677% (2021–2022) to 0.540% (2023). This is a temporal shift, not a model failure. Full tables, including the KD/SW-CKD temperature variants and the no-MDE run, are in `results/`.

## Study design

| Item | Detail |
| --- | --- |
| Data | NSDUH 2021–2023 public-use file, adults 18+; outcome `IRSUITRYYR` (past-year suicide attempt) |
| Sample | 139,524 adults, 1,395 attempts; weighted prevalence 0.631% |
| Split | Temporal: train 2021–2022 (94,391 adults, 926 cases); test 2023 (45,133 adults, 469 cases) |
| Predictors | 22 (21 in the no-MDE run): age, sex, race, education, marital status, work, income, county type, self-rated health, insurance, poverty, psychological distress, binge drinking, alcohol, cigarettes, marijuana, cocaine, heroin, methamphetamine, opioid misuse, arrest, MDE |
| Teachers | Random forest (ranger, 500 trees) and boosted trees (xgboost, early stopping), each raw and calibrated |
| Students | Sparse logistic (glmnet) score from 57–58 candidate terms, distilled at T = 1, 1.5 and 2, with and without the SW-CKD prior correction |
| Comparators | Plain lasso on 0/1 labels; class weights (± recalibration); undersampling; oversampling |
| Simulation | Plasmode: 3 true risk functions learned on NSDUH (additive, boosted, forest) × 5 prevalences (0.5, 1, 2, 5, 10%) × 200 replications = 3,000 |
| Metrics | AUROC, AUPRC, observed/expected, Brier score, calibration intercept and slope, top-5% capture, net benefit at 2× and 5× prevalence; simulation adds RMSE against the true risk |
| Compute | Purdue Anvil (NSF ACCESS): 120 GPU tasks × 25 replications (xgboost on CUDA, 16 threads, median 120 s per replication); real-data runs 36–42 min |
| Software | R 4.4.1; xgboost 3.4.1.1, ranger 0.18.0, glmnet 5.2, data.table, ggplot2 (see `sessionInfo.txt`) |

## Repository layout

```
results/
  real_data/main/      tables 0-4, bootstrap draws, run log, sessionInfo (all 22 predictors)
  real_data/no_mde/    the same for the run without the MDE predictor
  simulation/          table5_simulation_summary.csv (315 rows, with Monte Carlo SEs)
  simulation/raw/      sim_raw_001-120.csv: every replication
  simulation/logs/     one log per array task (120) plus the combine step
  figures/             the six cluster-generated figures
  combined/            both runs stacked with a `run` column (ALL_*.csv, KD_combined_*.csv)
  models/              truth_cache_*.rds: the learned true-risk functions used by the simulation
code/                  kd_nsduh.R (one script, all modes) and slurm/ job scripts
data/                  how to get the NSDUH file (not redistributed here)
```

### Table guide

| File | Contents |
| --- | --- |
| `table0_variables.csv` | Role → NSDUH variable mapping |
| `table1_sample.csv` | Train/test sizes, cases, weighted prevalence |
| `table2_test_metrics.csv` / `table2b_test_metrics_95CI.csv` | Every method × metric on 2023, with 95% CIs |
| `table3_paired_differences_vs_SWCKD.csv` | Paired bootstrap differences vs SW-CKD (GBM, T = 1), with CIs |
| `table4_student_score_coefficients.csv` | The distilled scores, term by term (log-odds and odds ratios) |
| `table5_simulation_summary.csv` | Simulation: truth × prevalence × method, with Monte Carlo SEs |

## Reproducing

1. `code/kd_nsduh.R` downloads the NSDUH 2021–2023 public-use file from SAMHSA on first run (see `data/README.md`).
2. Run the scripts in `code/slurm/` in the order given in `code/README.md`. The simulation is a 120-task job array followed by one combine job. With `set.seed(100)` and L'Ecuyer-CMRG streams, each replication gets the same random stream however the tasks are split.

The code and outputs use internal method names: `Student_hard` is the plain lasso on 0/1 labels, `SWCKD_<teacher>_T<t>` is the corrected student, and `KD_<teacher>_T<t>` is the uncorrected one.

## Caveats

- Both KD and SW-CKD students are fit with the survey weights; SW-CKD is KD plus an intercept shift. They therefore rank people identically, and at T = 1 (no softening) they are nearly the same model. SW-CKD's contribution is calibration under temperature softening, not discrimination.
- The student coefficients describe the teacher's learned risk function. They are not causal effects or adjusted odds ratios.
- Category labels in `table4` (for example `health5`, `age4`) use NSDUH codes; see the NSDUH codebook.

## Data use

NSDUH public-use data are provided by the Substance Abuse and Mental Health Services Administration (SAMHSA). The raw file is not included here. Users of the data must follow SAMHSA's data use terms, including never attempting to identify any respondent.
