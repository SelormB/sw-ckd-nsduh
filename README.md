# Survey-Weighted Calibrated Knowledge Distillation (SW-CKD) for a Rare Outcome: Adult Suicide Attempt in NSDUH 2021–2023

**Author:** Selorm Buaka, PhD Student, Applied Statistics and Research Methods, University of Northern Colorado ([ORCID 0009-0005-3991-4859](https://orcid.org/0009-0005-3991-4859))

**Compute:** Purdue Anvil (NSF ACCESS), GPU partition · **Language:** R 4.4.1 · **Seed:** 100

---

## Contents

1. [Summary](#summary)
2. [Why this study](#why-this-study)
3. [Research questions](#research-questions)
4. [Main findings](#main-findings)
5. [Data](#data)
6. [Methods](#methods)
7. [Results: real data](#results-real-data)
8. [Results: plasmode simulation](#results-plasmode-simulation)
9. [Interpretation](#interpretation)
10. [Limitations](#limitations)
11. [Reproducing the study](#reproducing-the-study)
12. [Repository layout and file guide](#repository-layout-and-file-guide)
13. [How to cite](#how-to-cite)
14. [References](#references)
15. [Data use](#data-use)

---

## Summary

Prediction models for rare outcomes are often "fixed" with class weights, undersampling or oversampling. These fixes can raise sensitivity, but they distort predicted risk. This study tests an alternative: **knowledge distillation**. A flexible tree-based teacher (a random forest or boosted trees) is trained first, and a small, interpretable lasso logistic score (the student) then learns from the teacher's calibrated probabilities instead of the 0/1 outcome. Everything respects the NSDUH survey design (weights, strata, PSUs).

The study has two parts. The real-data analysis trains on NSDUH 2021–2022 and tests on 2023: 139,524 adults, 1,395 past-year suicide attempts, weighted prevalence 0.63%. The plasmode simulation uses 3,000 replications across three true risk functions and five prevalences (0.5–10%).

**The distilled student matches or beats its teacher, and beats every imbalance fix, while staying calibrated. The advantage is a rare-event effect:** it is clearest at 0.5–1% prevalence and reverses for tree-shaped truths at 5–10%.

![Detection and calibration on the held-out year 2023](results/figures/fig2_detection_calibration_main.png)

---

## Why this study

- **Rare outcomes are hard to detect.** At 0.6% prevalence, a model can reach high AUROC and still rank few true cases near the top. AUPRC and top-percentile capture show this better.
- **Imbalance fixes trade calibration for sensitivity.** Reweighting or resampling the classes changes the base rate the model learns, so its predicted risks are inflated. That matters whenever a decision uses a risk threshold.
- **Flexible models are hard to deploy and explain.** Forests and boosted trees often rank well, but a public health program usually needs a short, transparent score.
- **Survey data need design-based methods.** NSDUH is a complex survey. Weights, strata and PSUs must enter both model fitting and uncertainty, or the results describe the sample rather than the population.

Knowledge distillation addresses all four: the teacher supplies a smooth, calibrated risk signal; the student turns it into a short score; and survey weights and design-based bootstrap keep the inference population-level.

---

## Research questions

1. Can a sparse logistic student distilled from a tree teacher match the teacher's discrimination for a rare outcome?
2. Does distillation detect rare cases better than class weights, undersampling or oversampling, without destroying calibration?
3. Does softening the teacher's probabilities with a temperature above 1 help, and does a prior correction (SW-CKD) repair the calibration cost of softening?
4. Under which conditions (true risk shape, prevalence) does distillation help or hurt? (Plasmode simulation.)
5. How much do the results depend on major depressive episode (MDE), a predictor whose diagnostic criteria include suicidal thoughts? (No-MDE sensitivity run.)

---

## Main findings

1. **The student matches or beats its teacher.** On 2023 data, the T = 1 students reach AUROC 0.931–0.932 and AUPRC 0.095–0.106. That is significantly better than the random-forest teacher, and a tie with the boosted teacher on AUROC (−0.006, 95% CI −0.017 to +0.004).
2. **Imbalance fixes break calibration and decisions.** Class weights, undersampling and oversampling over-predict risk 40–60-fold (observed/expected 0.016–0.023), and their net benefit at a threshold of 5× prevalence is −22 per 1,000 adults: worse than treating no one. Recalibration restores the risk level, but their AUPRC stays 0.035–0.046 below the student's.
3. **Temperature > 1 never helps.** Plain KD at T = 1.5–2 under-predicts risk 4–9-fold (O/E 0.11–0.25). SW-CKD's prior correction brings O/E back to about 0.82, but nothing improves discrimination: AUROC and AUPRC fall slightly as T rises.
4. **The gain is a rare-event effect.** In the simulation, the student beats the best teacher on AUPRC at 0.5% prevalence under all three true risk functions. It beats the best imbalance fix in all 15 settings. With tree-shaped truths at 5–10%, the matching teacher wins (by up to 0.027 AUPRC).
5. **MDE matters little.** Without it, student AUROC moves from 0.931 to 0.930. Serious psychological distress absorbs the signal: its odds ratio in the score rises from 7.45 to 12.94.

---

## Data

| Item | Detail |
| --- | --- |
| Source | NSDUH 2021–2023 public-use file (SAMHSA), tab-delimited |
| Population | Adults 18+ (age category 1, ages 12–17, removed) with a valid outcome and a positive weight |
| Outcome | `IRSUITRYYR`: imputed past-year suicide attempt (1 = yes) |
| Sample | 139,524 adults; 1,395 attempts; weighted prevalence 0.631% |
| Split | Temporal, deployment-realistic: train 2021–2022 (94,391 adults, 926 attempts, 0.677%), test 2023 (45,133 adults, 469 attempts, 0.540%) |
| Weight | `ANALWT2_C1` (single-year analysis weight in the combined file); strata `VESTR_C`; PSU `VEREP` (PSU = stratum × VEREP) |
| Predictors | 22 in the main run, 21 in the no-MDE run (full mapping in `table0_variables.csv`) |

**Predictors used:** age group (`CATAG6`), sex (`IRSEX`), race/ethnicity (`NEWRACE2`), education (`IREDUHIGHST2`), marital status (`IRMARIT`), work status (`IRWRKSTAT`), family income (`INCOME`), county type (`COUTYP4`), self-rated health (`HEALTH`), insurance (`IRINSUR4`), poverty level (`POVERTY3`), serious psychological distress past year (`SPDPSTYR`), binge drinking past month (`BNGDRKMON`), alcohol past year (`ALCYR`), cigarettes past month (`CIGMON`), marijuana (`MRJYR`), cocaine (`COCYR`), heroin (`HERYR`), methamphetamine (`METHAMYR`), opioid misuse (`OPINMYR`), ever arrested/booked (`BOOKED`), and major depressive episode past year (`IRAMDEYR`, main run only).

**Deliberately excluded to prevent leakage:**
- **Suicidal ideation and plan items:** NSDUH asks about attempts only of people who report ideation, so these items would reveal the outcome.
- **Past-year mental health treatment:** it can be a consequence of an attempt rather than a predictor.

**Coding:** variables with 15 or fewer distinct values are treated as categorical. NSDUH special codes (85, 94, 97, 98, 99) are kept as their own level, an explicit "missing/refused" category, so no respondent is dropped for item nonresponse.

---

## Methods

### Teachers (nonparametric, survey-weighted, calibrated)

- **Random forest:** `ranger` probability forest, 500 trees (250 in each simulation replication), minimum node size 50, case weights equal to the survey weights.
- **Boosted trees:** `xgboost` (CUDA build) with learning rate 0.05, depth 4, `min_child_weight` 5, subsample 0.8, `colsample_bytree` 0.8, and survey weights. The number of rounds is chosen by early stopping on out-of-fold log loss: 63 rounds in the main run, 67 without MDE.
- **Cross-fitting:** 5 folds built from whole PSUs, so a cluster is never split. Out-of-fold predictions feed both calibration and distillation; no model ever sees its own training labels.
- **Calibration:** weighted isotonic regression (pool-adjacent-violators) learned out of fold. It is monotone and assumes no functional form.

### Students (sparse, interpretable)

Every student is a lasso logistic score fit with `cv.glmnet` (λ = lambda.1se, survey weights, the same PSU folds) on 57–58 candidate terms. The students differ only in their target:

| Method (code name) | Target the student learns from |
| --- | --- |
| Plain lasso (`Student_hard`) | the 0/1 outcome |
| Class weights (`ClassWeights`) | 0/1, with weights rescaled so both classes carry equal total weight |
| Class weights + recalibration (`ClassWeights_recal`) | as above, then an intercept shift back to the training prevalence |
| Undersampling (`Undersample`) | 0/1 after dropping negatives to a 1:1 ratio |
| Oversampling (`Oversample`) | 0/1 after duplicating positives to a 1:1 ratio |
| Knowledge distillation (`KD_<teacher>_T<t>`) | the teacher's calibrated, out-of-fold probability, softened by temperature *t* |
| SW-CKD (`SWCKD_<teacher>_T<t>`) | the same student as KD, plus a prior correction |

**Temperature softening.** For a teacher probability $p$ and temperature $T$, the soft target is

$$\tilde p = \operatorname{logit}^{-1}\!\left(\frac{\operatorname{logit}(p)}{T}\right).$$

T = 1 leaves $p$ unchanged; T > 1 pulls every probability toward 0.5.

**Prior correction (SW-CKD).** The student's linear predictor $\eta$ is shifted by a constant $c$, chosen so the survey-weighted mean predicted risk equals the weighted training prevalence $\pi$:

$$\sum_i w_i\,\operatorname{logit}^{-1}(\eta_i + c) \Big/ \sum_i w_i = \pi.$$

Because one constant is added to every score, SW-CKD ranks people exactly like KD; it changes only the risk level.

### Performance measures (all survey-weighted)

| Measure | Meaning |
| --- | --- |
| AUROC | probability that a random case outranks a random non-case |
| AUPRC | average precision: how concentrated the true cases are among the highest scores (chance level = prevalence, about 0.005) |
| O/E | observed / expected events; 1 = calibrated, below 1 = over-prediction |
| Brier score | mean squared error of the predicted risk |
| Calibration intercept and slope | from a weighted logistic recalibration; ideal 0 and 1 |
| Top-5% capture | share of all attempts that fall in the top 5% of predicted risk |
| Net benefit | decision-curve net benefit at thresholds of 2× and 5× prevalence |

### Uncertainty

95% confidence intervals come from **1,000 Rao-Wu design-based bootstrap replicates**: PSUs are resampled within strata, and the survey weights are rescaled. Every method is scored on the same replicates, so method differences (Table 3) are paired.

### Plasmode simulation

The simulation keeps the real NSDUH covariates and survey weights and replaces only the outcome, so the true risk of every person is known.

1. **Three true risk functions, all learned from NSDUH:** the calibrated forest (step-shaped, with interactions), the calibrated boosted trees (sharper interactions), and a cross-fitted lasso (smooth and additive). Each truth favours a different kind of learner, which removes the "home advantage" a single truth would give.
2. **Five prevalences** (0.5, 1, 2, 5, 10%), set by shifting each truth on the logit scale.
3. **For each replication:** resample the training (94,391) and test (45,133) rows with replacement, draw Bernoulli outcomes from the true risk, and refit every method from scratch.
4. **200 replications per setting**: 3 × 5 × 200 = 3,000 in total, run as a 120-task GPU array of 25 replications each. Each replication has its own random stream (`set.seed(100 + 100000·cell + rep)`), so the results do not depend on how the work was split.
5. **Extra measures** possible because the truth is known: O/E against the true risk, and RMSE of the predicted risk.

---

## Results: real data

### Test year 2023, main model

| Method | AUROC [95% CI] | AUPRC [95% CI] | O/E | Calibration slope | Top-5% capture | Net benefit per 1,000 (5× prevalence) |
| --- | --- | --- | --- | --- | --- | --- |
| SW-CKD, forest teacher, T = 1 | 0.932 [0.912, 0.950] | 0.106 [0.073, 0.146] | 0.84 | 1.19 | 0.59 | 1.9 |
| SW-CKD, boosted teacher, T = 1 | 0.931 [0.913, 0.948] | 0.095 [0.065, 0.139] | 0.83 | 1.10 | 0.58 | 1.7 |
| Teacher, boosted trees (raw) | 0.925 [0.901, 0.947] | 0.092 [0.061, 0.129] | 0.84 | 1.09 | 0.58 | 1.8 |
| Teacher, boosted trees (calibrated) | 0.924 [0.901, 0.946] | 0.076 [0.053, 0.103] | 0.83 | 1.00 | 0.58 | 1.9 |
| Teacher, random forest (raw) | 0.912 [0.878, 0.944] | 0.083 [0.057, 0.119] | 0.79 | 0.86 | 0.60 | 1.8 |
| Class weights + recalibration | 0.915 [0.889, 0.937] | 0.060 [0.044, 0.082] | 0.82 | 1.30 | 0.50 | 1.4 |
| Class weights | 0.915 [0.889, 0.937] | 0.060 [0.044, 0.082] | 0.02 | 1.30 | 0.50 | −22.2 |
| Oversampling | 0.914 [0.887, 0.939] | 0.060 [0.044, 0.081] | 0.02 | 1.29 | 0.44 | −22.2 |
| Undersampling | 0.901 [0.871, 0.928] | 0.057 [0.041, 0.078] | 0.02 | 1.39 | 0.45 | −22.2 |
| Plain lasso, 0/1 labels | 0.887 [0.855, 0.916] | 0.049 [0.036, 0.065] | 0.81 | 1.41 | 0.42 | 1.4 |

O/E is about 0.83 for every well-calibrated method because attempt prevalence fell from 0.677% (2021–2022) to 0.540% (2023). This is a temporal shift that a train-on-the-past model cannot see, not a model failure.

### Paired differences against SW-CKD (boosted teacher, T = 1)

| Method | AUROC difference [95% CI] | AUPRC difference [95% CI] |
| --- | --- | --- |
| Teacher, boosted trees (raw) | −0.006 [−0.017, +0.004] | −0.005 [−0.021, +0.010] |
| Teacher, boosted trees (calibrated) | −0.008 [−0.019, +0.004] | −0.023 [−0.043, −0.005] |
| Teacher, random forest (raw) | −0.020 [−0.039, −0.000] | −0.014 [−0.033, +0.002] |
| Class weights | −0.017 [−0.026, −0.008] | −0.038 [−0.063, −0.016] |
| Oversampling | −0.017 [−0.030, −0.005] | −0.039 [−0.064, −0.017] |
| Undersampling | −0.030 [−0.046, −0.015] | −0.042 [−0.067, −0.020] |
| Plain lasso, 0/1 labels | −0.044 [−0.063, −0.027] | −0.051 [−0.080, −0.025] |

Negative means worse than SW-CKD. All differences are in `table3_paired_differences_vs_SWCKD.csv`, for every metric.

### Effect of temperature (main run)

| Student | T | AUROC | AUPRC | O/E | Calibration slope | Net benefit per 1,000 (5× prevalence) |
| --- | --- | --- | --- | --- | --- | --- |
| KD = SW-CKD, boosted teacher | 1 | 0.931 | 0.095 | 0.83 | 1.10 | 1.7 |
| KD, boosted teacher | 1.5 | 0.930 | 0.095 | 0.24 | 1.56 | 0.7 |
| SW-CKD, boosted teacher | 1.5 | 0.930 | 0.095 | 0.82 | 1.56 | 1.7 |
| KD, boosted teacher | 2 | 0.929 | 0.088 | 0.11 | 2.01 | −14.2 |
| SW-CKD, boosted teacher | 2 | 0.929 | 0.088 | 0.81 | 2.01 | 1.6 |
| KD = SW-CKD, forest teacher | 1 | 0.932 | 0.106 | 0.84 | 1.19 | 1.9 |
| KD, forest teacher | 2 | 0.930 | 0.103 | 0.12 | 2.09 | −12.9 |
| SW-CKD, forest teacher | 2 | 0.930 | 0.103 | 0.82 | 2.09 | 1.8 |

Softening flattens the student (the calibration slope rises from about 1.1 to 2.0). The prior correction fixes the overall risk level, but not that flattening.

### Sensitivity: without MDE

| Method | AUROC, main | AUROC, no MDE | AUPRC, main | AUPRC, no MDE |
| --- | --- | --- | --- | --- |
| SW-CKD, forest teacher, T = 1 | 0.932 | 0.930 | 0.106 | 0.097 |
| SW-CKD, boosted teacher, T = 1 | 0.931 | 0.930 | 0.095 | 0.090 |
| Teacher, boosted trees (raw) | 0.925 | 0.922 | 0.092 | 0.077 |
| Teacher, random forest (raw) | 0.912 | 0.908 | 0.083 | 0.066 |
| Class weights + recalibration | 0.915 | 0.910 | 0.060 | 0.053 |
| Plain lasso, 0/1 labels | 0.887 | 0.879 | 0.049 | 0.043 |

The ordering is unchanged. Without MDE, both boosted teachers become significantly worse than the student on AUPRC (−0.013 and −0.021).

![Detection and calibration without MDE](results/figures/fig2_detection_calibration_no_mde.png)

### The distilled score

The student distilled from the boosted teacher keeps 30 of 58 candidate terms (29 of 57 without MDE). Its largest terms:

| Term (NSDUH code) | Odds ratio, main | Odds ratio, no MDE |
| --- | --- | --- |
| Serious psychological distress, past year (`distress1`) | 7.45 | 12.94 |
| Major depressive episode, past year (`mde1`) | 4.31 | — |
| Opioid misuse, past year (`opioid1`) | 2.12 | 2.05 |
| Methamphetamine use, past year (`meth1`) | 1.69 | 1.59 |
| Self-rated health, level 5 (`health5`) | 1.48 | 1.80 |
| Marital status, level 4 (`marital4`) | 1.42 | 1.44 |
| Age group 4 (`age4`) | 0.67 | 0.56 |
| Age group 5 (`age5`) | 0.70 | 0.61 |
| Education, level 11 (`educ11`) | 0.64 | 0.57 |

These odds ratios describe the teacher's learned risk function, compressed into a linear score. They are not causal effects or covariate-adjusted associations. Category levels follow the NSDUH codebook.

### Calibration by risk decile

![Calibration by decile of predicted risk, main run](results/figures/fig1_calibration_main.png)

The T = 1 students and the teachers track the diagonal. The imbalance fixes and uncorrected KD at T > 1 sit far off it. Deciles with no observed attempts are drawn at the bottom of the axis.

---

## Results: plasmode simulation

### Detection (AUPRC, mean of 200 replications)

| True risk | Prevalence | Best teacher | Best T = 1 student | Best imbalance fix | Plain lasso |
| --- | --- | --- | --- | --- | --- |
| Additive | 0.5% | 0.071 | **0.078** | 0.050 | 0.043 |
| Additive | 1% | 0.127 | **0.134** | 0.106 | 0.094 |
| Additive | 2% | 0.219 | **0.225** | 0.200 | 0.194 |
| Additive | 5% | 0.376 | **0.382** | 0.366 | 0.364 |
| Additive | 10% | 0.494 | **0.499** | 0.492 | 0.487 |
| Boosted | 0.5% | 0.063 | **0.066** | 0.047 | 0.038 |
| Boosted | 1% | 0.118 | **0.121** | 0.098 | 0.085 |
| Boosted | 2% | **0.210** | 0.209 | 0.182 | 0.174 |
| Boosted | 5% | **0.392** | 0.383 | 0.362 | 0.362 |
| Boosted | 10% | **0.545** | 0.531 | 0.519 | 0.519 |
| Forest | 0.5% | 0.053 | **0.055** | 0.043 | 0.033 |
| Forest | 1% | 0.104 | **0.105** | 0.087 | 0.075 |
| Forest | 2% | **0.196** | 0.189 | 0.169 | 0.164 |
| Forest | 5% | **0.380** | 0.359 | 0.341 | 0.340 |
| Forest | 10% | **0.529** | 0.502 | 0.491 | 0.492 |

The Monte Carlo SE is at most 0.002 for AUPRC and 0.003 for AUROC. The average number of training events per replication ranges from 688 at 0.5% to 12,467 at 10%.

![Simulation: AUPRC relative to the plain lasso](results/figures/fig4_simulation_auprc.png)

### Calibration against the true risk (O/E, averaged over the three truths)

| Prevalence | Boosted teacher | SW-CKD T = 1 | SW-CKD T = 2 | KD T = 2 | Class weights | Class weights + recal. | Under-sampling | Over-sampling | Plain lasso |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0.5% | 1.02 | 1.00 | 0.98 | 0.11 | 0.02 | 0.99 | 0.02 | 0.02 | 0.98 |
| 1% | 1.01 | 0.99 | 0.97 | 0.16 | 0.03 | 0.99 | 0.04 | 0.04 | 0.98 |
| 2% | 1.01 | 1.00 | 0.98 | 0.22 | 0.07 | 0.99 | 0.08 | 0.08 | 0.99 |
| 5% | 1.01 | 1.00 | 0.98 | 0.35 | 0.15 | 1.00 | 0.18 | 0.19 | 1.00 |
| 10% | 1.00 | 1.00 | 0.99 | 0.48 | 0.28 | 1.00 | 0.32 | 0.33 | 1.00 |

![Simulation: calibration against the true risk](results/figures/fig3_simulation_calibration.png)

---

## Interpretation

**What the results support:**

1. Distilling a calibrated tree teacher into a sparse, survey-weighted lasso score at T = 1 keeps (boosted teacher) or improves (forest teacher) the teacher's discrimination for a rare outcome. It also gives a 30–34-term score that can be printed and audited.
2. The standard imbalance fixes are the wrong tool when predicted risk is used for decisions: they inflate risk 40–60-fold and make net benefit negative. Even after recalibration they detect fewer cases than the distilled student.
3. Distillation helps most when events are rare (0.5–1%), which is exactly the setting of suicide-attempt prediction. As events become common, a matching flexible teacher pulls ahead.

**What they do not support:**

- That SW-CKD discriminates better than plain KD: the two have identical ranking metrics at every temperature. SW-CKD's contribution is calibration under softening.
- That a higher temperature helps. T = 1 is never beaten beyond its confidence interval.
- Causal claims about any predictor.

---

## Limitations

- **One survey, one outcome.** The results are for NSDUH adults and self-reported past-year suicide attempt; other outcomes and surveys may differ.
- **Temporal shift.** The 2023 prevalence was lower than in 2021–2022, so every model over-predicts by about 20% on the test year. Recalibrating to the current year would be needed in deployment.
- **The simulation truths are learned from the same data.** This keeps the simulation realistic, but the truths share NSDUH's covariate structure; truths with very different structure were not tested.
- **The student is linear.** It cannot represent interactions the teacher learns. That is the trade for interpretability, and the reason the teacher wins with tree-shaped truths at higher prevalence.
- **Wide confidence intervals for AUPRC.** With 469 test-year cases, the AUPRC intervals are about ±0.04; several pairwise differences are not significant.
- **The MDE predictor.** Its diagnostic criteria include suicidal thoughts. The no-MDE run shows the conclusions do not depend on it, but the main model should be read with that in mind.

---

## Reproducing the study

1. **Get the code and data.** `code/kd_nsduh.R` downloads the NSDUH 2021–2023 public-use file from SAMHSA on its first run (see `data/README.md`).
2. **Run on a Slurm cluster** in the order given in `code/README.md`:
   1. install the GPU build of xgboost;
   2. run the real-data analysis, which also saves the three true risk functions;
   3. run the pilot timing;
   4. run the 120-task simulation array;
   5. combine the simulation output;
   6. run the no-MDE analysis.
3. **Or run it on a desktop.** Run `kd_nsduh.R` as is (`KD_MODE=full`): it does every step at reduced size (fewer trees, bootstrap draws and replications).

| Step | Resources (Anvil) | Time |
| --- | --- | --- |
| Real-data run (fit + 1,000 bootstrap reps) | 1 A100 GPU, 16 cores | 36–42 min |
| One simulation replication (all 21 methods) | 1 GPU, 16 cores | 103–148 s (median 120) |
| Full simulation (3,000 replications) | 120 array tasks, up to 40 at once | about 100 GPU-hours in total |
| Combine | 1 core | under 1 min |

Software: R 4.4.1, xgboost 3.4.1.1 (CUDA), ranger 0.18.0, glmnet 5.2, Matrix 1.7-0, data.table, ggplot2 3.5.1. Exact versions are in `results/real_data/*/sessionInfo.txt`. RNG: L'Ecuyer-CMRG, seed 100.

---

## Repository layout and file guide

```
code/
  kd_nsduh.R           one script, all modes (real | sim | combine | full)
  slurm/               Anvil job scripts (GPU and CPU versions)
  README.md            run order and how the methods differ
data/
  README.md            how the NSDUH file is obtained (not redistributed)
results/
  real_data/main/      main run: tables 0-4, bootstrap draws, log, timing, sessionInfo
  real_data/no_mde/    the same without the MDE predictor
  simulation/          table5_simulation_summary.csv
  simulation/raw/      sim_raw_001-120.csv: one row per replication x method (63,000 rows)
  simulation/logs/     120 task logs plus the combine log
  figures/             six cluster-generated figures
  combined/            both runs stacked with a `run` column
  models/              truth_cache_*.rds: the three learned true risk functions
```

| File | Contents |
| --- | --- |
| `table0_variables.csv` | predictor role → NSDUH variable |
| `table1_sample.csv` | train/test size, cases, weighted prevalence |
| `table2_test_metrics.csv` | every method × metric on 2023 |
| `table2b_test_metrics_95CI.csv` | the 95% design-based CIs for table 2 |
| `table3_paired_differences_vs_SWCKD.csv` | paired bootstrap differences against SW-CKD (boosted teacher, T = 1), with CIs |
| `table4_student_score_coefficients.csv` | the distilled scores, term by term (log-odds, odds ratio) |
| `boot_draws.csv` | all 1,000 bootstrap replicates × 21 methods × 9 metrics |
| `table5_simulation_summary.csv` | simulation means with Monte Carlo SEs, by truth × prevalence × method |
| `sim_raw_###.csv` | columns: truth, prev, rep, method, events_train, true_O_E, rmse_risk, AUROC, AUPRC, capture_top5, null_model (1 = lasso shrank to the intercept), secs |

**Method names used in the files:** `Student_hard` = plain lasso on 0/1 labels · `KD_RF_T2` = KD from the forest teacher at T = 2 · `SWCKD_GBM_T1` = SW-CKD from the boosted teacher at T = 1 · `_raw` / `_calibrated` = teacher before/after isotonic calibration.

---

## How to cite

> Buaka, S. (2026). *Survey-weighted calibrated knowledge distillation (SW-CKD) for a rare outcome: adult suicide attempt in NSDUH 2021–2023* [Code and results]. GitHub. https://github.com/SelormBuaka/sw-ckd-nsduh

A machine-readable version is in `CITATION.cff`; GitHub shows it under "Cite this repository".

## References

1. Center for Behavioral Health Statistics and Quality. National Survey on Drug Use and Health (NSDUH) public-use data files, 2021–2023. Substance Abuse and Mental Health Services Administration.
2. Chen, T., & Guestrin, C. (2016). XGBoost: A scalable tree boosting system. *Proceedings of the 22nd ACM SIGKDD International Conference on Knowledge Discovery and Data Mining*, 785–794.
3. Franklin, J. M., Schneeweiss, S., Polinski, J. M., & Rassen, J. A. (2014). Plasmode simulation for the evaluation of pharmacoepidemiologic methods in complex healthcare databases. *Computational Statistics & Data Analysis*, 72, 219–226.
4. Friedman, J., Hastie, T., & Tibshirani, R. (2010). Regularization paths for generalized linear models via coordinate descent. *Journal of Statistical Software*, 33(1), 1–22.
5. Hinton, G., Vinyals, O., & Dean, J. (2015). Distilling the knowledge in a neural network. arXiv:1503.02531.
6. King, G., & Zeng, L. (2001). Logistic regression in rare events data. *Political Analysis*, 9(2), 137–163.
7. Morris, T. P., White, I. R., & Crowther, M. J. (2019). Using simulation studies to evaluate statistical methods. *Statistics in Medicine*, 38(11), 2074–2102.
8. Rao, J. N. K., & Wu, C. F. J. (1988). Resampling inference with complex survey data. *Journal of the American Statistical Association*, 83(401), 231–241.
9. Saito, T., & Rehmsmeier, M. (2015). The precision-recall plot is more informative than the ROC plot when evaluating binary classifiers on imbalanced datasets. *PLoS ONE*, 10(3), e0118432.
10. Van Calster, B., McLernon, D. J., van Smeden, M., Wynants, L., & Steyerberg, E. W. (2019). Calibration: the Achilles heel of predictive analytics. *BMC Medicine*, 17, 230.
11. van den Goorbergh, R., van Smeden, M., Timmerman, D., & Van Calster, B. (2022). The harm of class imbalance corrections for risk prediction models: illustration and simulation using logistic regression. *Journal of the American Medical Informatics Association*, 29(9), 1525–1534.
12. Vickers, A. J., & Elkin, E. B. (2006). Decision curve analysis: a novel method for evaluating prediction models. *Medical Decision Making*, 26(6), 565–574.
13. Wright, M. N., & Ziegler, A. (2017). ranger: A fast implementation of random forests for high dimensional data in C++ and R. *Journal of Statistical Software*, 77(1), 1–17.
14. Zadrozny, B., & Elkan, C. (2002). Transforming classifier scores into accurate multiclass probability estimates. *Proceedings of the 8th ACM SIGKDD International Conference on Knowledge Discovery and Data Mining*, 694–699.

Software: R packages `ranger`, `xgboost`, `glmnet`, `Matrix`, `data.table` and `ggplot2` (exact versions in `results/real_data/*/sessionInfo.txt`).

---

## Data use

NSDUH public-use data are provided by the Substance Abuse and Mental Health Services Administration (SAMHSA). The raw file is not included in this repository. Users must follow SAMHSA's data use terms, including never attempting to identify any respondent.

This work studies suicide-attempt prediction for population-level research. If you or someone you know is struggling, call or text 988 (U.S. Suicide & Crisis Lifeline).
