## =====================================================================
## Survey-Weighted, Calibrated Knowledge Distillation (SW-CKD) for a rare
## outcome: past-year suicide attempt among U.S. adults, NSDUH 2021-2023
## Selorm Buaka -- v2: one script for the desktop (click "Source") AND Anvil
##   desktop: run as is (MODE = "full").
##   Anvil:   settings come from environment variables set in the slurm scripts
##            (MODE = real | sim | combine); see the README.
##
## Question: can a small, interpretable student model learn from a flexible,
## calibrated teacher's soft probabilities and match the minority-class
## detection of imbalance "fixes" (class weights, under/over-sampling)
## WITHOUT destroying calibration -- with the survey design respected?
##
## No distribution is assumed for any predictor or risk:
##  * teacher  = probability random forest (nonparametric), cross-fitted by PSU
##  * calibration = weighted isotonic regression (nonparametric, monotone only)
##  * metrics  = survey-weighted, rank/empirical (AUROC, AUPRC, O/E, net benefit)
##  * uncertainty = design-based Rao-Wu bootstrap of PSUs within strata
##  * simulation truth = risk function LEARNED from NSDUH (plasmode), not invented
## The student is a sparse logistic score: a deliberate, interpretable working
## model for deployment (a functional form, not a distributional assumption).
##
## Output: Downloads/SRM_KD_NSDUH_desktop (tables, figures, log, timing).
## First run downloads the SAMHSA public-use file (~100-300 MB, once).
## =====================================================================

## ---------------- settings: desktop defaults, overridden by environment variables on Anvil
env_num <- function(n, d) { v <- Sys.getenv(n); if (nzchar(v)) as.numeric(strsplit(v, ",")[[1]]) else d }
env_chr <- function(n, d) { v <- Sys.getenv(n); if (nzchar(v)) strsplit(v, ",")[[1]] else d }
MODE        <- env_chr("KD_MODE", "full")      # full (desktop) | real | sim | combine
SEED        <- 100
N_TREES     <- env_num("KD_NTREES", 300)       # teacher forest size          (Anvil: 1000)
K_FOLDS     <- 5                               # cross-fitting folds (by PSU)
B_BOOT      <- env_num("KD_BBOOT", 200)        # design-based bootstrap reps  (Anvil: 1000)
TEMPS       <- env_num("KD_TEMPS", c(1, 2))    # distillation temperatures    (Anvil: 1,1.5,2,3)
SIM_TRUTH   <- env_chr("KD_TRUTH", c("forest", "boosted", "additive"))  # three risk functions learned from NSDUH
GBM_MAXROUNDS <- env_num("KD_GBM_ROUNDS", 2000)  # boosting rounds cap; early stopping picks the number
GBM_DEVICE  <- env_chr("KD_DEVICE", "cpu")     # "cpu" (desktop) or "cuda" (Anvil GPU node, GPU build of xgboost)
SIM_PREV    <- env_num("KD_PREV", c(0.005, 0.02, 0.05))      # target prevalences
SIM_REPS    <- env_num("KD_REPS", 3)           # replications per cell        (Anvil: 200)
SIM_NTRAIN  <- env_num("KD_NTRAIN", 20000)     # simulated training size      (Anvil: 94391 = full)
SIM_NTEST   <- env_num("KD_NTEST", 20000)
SIM_CHUNK   <- env_num("KD_CHUNK", SIM_REPS)   # replications per array task (Anvil)
INCLUDE_MDE <- as.logical(Sys.getenv("KD_INCLUDE_MDE", "TRUE"))     # major depressive episode as predictor (its criteria include suicidal thoughts)
INCLUDE_MHTREAT <- FALSE # past-year mental health treatment: can be a CONSEQUENCE of an attempt (leakage)
N_THREADS   <- env_num("SLURM_CPUS_PER_TASK", max(1, parallel::detectCores() - 1))
TASK_ID     <- env_num("SLURM_ARRAY_TASK_ID", NA)

## ---------------- output folder, logging
home    <- if (.Platform$OS.type == "windows") Sys.getenv("USERPROFILE") else path.expand("~")
out_dir <- env_chr("KD_OUT", file.path(home, "Downloads", "SRM_KD_NSDUH_desktop"))
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
log_file <- file.path(out_dir, if (is.na(TASK_ID)) paste0("run_log_", MODE, ".txt") else sprintf("run_log_sim_%03d.txt", TASK_ID))
cat("", file = log_file)
say <- function(...) { m <- paste0(format(Sys.time(), "%H:%M:%S"), "  ", ...)
                       cat(m, "\n"); cat(m, "\n", file = log_file, append = TRUE) }
T_START <- Sys.time()

## ---------------- packages
pkgs <- c("data.table", "ranger", "glmnet", "Matrix", "ggplot2", "xgboost")
need <- pkgs[!vapply(pkgs, requireNamespace, logical(1), quietly = TRUE)]
if (length(need)) install.packages(need, repos = "https://cloud.r-project.org")
suppressPackageStartupMessages({ library(data.table); library(ranger); library(glmnet)
                                 library(Matrix); library(ggplot2); library(xgboost) })
RNGkind("L'Ecuyer-CMRG"); set.seed(SEED)
say("packages ready; ", N_THREADS, " threads; output: ", out_dir)
## device settings for the boosted teacher (xgboost >= 2.0 uses device = "cuda";
## older versions use tree_method = "gpu_hist")
gbm_device_par <- function() {
  if (GBM_DEVICE != "cuda") return(list(tree_method = "hist"))
  if (packageVersion("xgboost") >= "2.0.0") list(tree_method = "hist", device = "cuda") else list(tree_method = "gpu_hist")
}
if (GBM_DEVICE == "cuda") {                    # fail loudly if the GPU is not really being used
  chk <- tryCatch(withCallingHandlers({
      dm <- xgb.DMatrix(matrix(runif(2000), 1000), label = rbinom(1000, 1, .5))
      xgb.train(params = c(list(objective = "binary:logistic"), gbm_device_par()), data = dm, nrounds = 2, verbose = 0)
      "ok" },
    warning = function(w) if (grepl("cuda|gpu|cpu|device", conditionMessage(w), ignore.case = TRUE))
                             stop("GPU not used: ", conditionMessage(w))),
    error = function(e) conditionMessage(e))
  if (!identical(chk, "ok")) stop("KD_DEVICE = cuda but xgboost cannot use the GPU: ", chk,
                                  "\n  -> install the GPU build of xgboost (see README) and run on a GPU node.")
  say("xgboost ", as.character(packageVersion("xgboost")), " is using the GPU (CUDA)")
} else say("xgboost ", as.character(packageVersion("xgboost")), " on CPU")

figure <- function(name, p, w = 9, h = 4.5) {
  tryCatch(print(p), error = function(e) message("(enlarge the Plots pane to view ", name, ")"))
  ggsave(file.path(out_dir, paste0(name, ".png")), p, width = w, height = h, dpi = 300)
  say("saved figure ", name, ".png")
}

## =====================================================================
## 1. DATA: NSDUH 2021-2023 combined public-use file (tab-delimited)
## =====================================================================
zip_url  <- "https://www.samhsa.gov/data/system/files/media-puf-file/nsduh-2021-2023-ds0001-bndl-data-tsv_v1.zip"
zip_file <- file.path(out_dir, "nsduh_2021_2023_tsv.zip")
if (!file.exists(zip_file)) {
  say("downloading NSDUH 2021-2023 public-use file (one time) ...")
  options(timeout = max(3600, getOption("timeout")))
  download.file(zip_url, zip_file, mode = "wb")
}
tsv <- unzip(zip_file, list = TRUE)$Name
tsv <- tsv[grepl("\\.(tsv|txt|tab)$", tsv, ignore.case = TRUE)][1]
if (is.na(tsv)) stop("No tab-delimited file found in the zip. Contents: ",
                     paste(unzip(zip_file, list = TRUE)$Name, collapse = ", "))
tsv_path <- file.path(out_dir, basename(tsv))
if (!file.exists(tsv_path)) unzip(zip_file, files = tsv, exdir = out_dir, junkpaths = TRUE)

hdr <- names(fread(tsv_path, nrows = 0))
lc  <- tolower(hdr)
pick <- function(cands) { i <- match(cands, lc); i <- i[!is.na(i)]; if (length(i)) hdr[i[1]] else NA_character_ }

## design + outcome (imputed adult past-year suicide attempt; edited version as fallback)
## combined 2021-2023 file: ANALWT2_C1 = weight for single-year analyses (each year
## weighted to the full population); used here because training pools years with equal
## standing and the test set is one year. All metrics are ratios, so the scale cancels.
v_w    <- pick(c("analwt2_c1", "analwt2_c", "analwt_c", "analwt2_c3", "analwt"))
v_str  <- pick(c("vestr_c", "vestr"))
v_psu  <- pick(c("verep"))
v_y    <- pick(c("irsuitryyr", "suictry", "irsuicttry"))
v_year <- pick(c("year", "filedate", "nsduhyear"))
v_age  <- pick(c("catag6", "catage", "catag3", "catag7"))
if (any(is.na(c(v_w, v_str, v_psu, v_y))))
  stop("Design or outcome variable not found. Suicide-related names in the file: ",
       paste(hdr[grepl("sui", lc)], collapse = ", "),
       " | weight-like: ", paste(hdr[grepl("analw", lc)], collapse = ", "))

## predictors: demographic, social, health, substance use. Each entry lists
## candidate names in order of preference; whatever is present is used.
## Suicide ideation / plan items are EXCLUDED on purpose: the attempt question
## is asked only of people who report ideation, so they would leak the outcome.
pred_cands <- list(
  age = c("catag6", "catag7", "catage"), sex = c("irsex"), race = c("newrace2"),
  educ = c("ireduhighst2", "eduhighcat"), marital = c("irmarit", "irmaritstat"),
  work = c("irwrkstat", "wrkstatwk2"), income = c("income", "irfamin3", "irpinc3"),
  county = c("coutyp4", "coutyp2"), health = c("health", "healthstat"),
  insured = c("irinsur4"), poverty = c("poverty3"),
  distress = c("spdpstyr", "spdyr", "k6scyr", "k6scmax"),
  binge = c("bngdrkmon", "binge"), alcyr = c("alcyr"), cig = c("cigmon", "cigyr"),
  mj = c("mrjyr"), coc = c("cocyr"), her = c("heryr"), meth = c("methamyr", "methyr"),
  opioid = c("opinmyr", "pnranyr", "opmisuseyr"), sud = c("udpyilal", "udpyill", "sudyr", "irsudpyr"),
  arrest = c("booked", "nobookyr"))
if (INCLUDE_MHTREAT) pred_cands$mh_treat <- c("mhtrtpy", "amhtxrc3", "amhtxrc4")  # may follow an attempt
if (INCLUDE_MDE) pred_cands$mde <- c("iramdeyr", "amdeyr")   # note: MDE criteria include suicidal thoughts;
                                                              # set INCLUDE_MDE <- FALSE for a stricter screen
pred_vars <- unlist(lapply(pred_cands, pick)); pred_vars <- pred_vars[!is.na(pred_vars)]
say("predictors found (", length(pred_vars), "): ", paste(names(pred_vars), pred_vars, sep = "=", collapse = ", "))
if (length(pred_vars) < 8) stop("Too few predictors matched; check names in the codebook.")

keep <- unique(c(v_w, v_str, v_psu, v_y, v_year, v_age, pred_vars)); keep <- keep[!is.na(keep)]
say("reading ", length(keep), " columns from ", basename(tsv_path), " ...")
raw <- fread(tsv_path, select = keep, showProgress = FALSE)
setnames(raw, tolower(names(raw)))
v <- function(x) tolower(x)

## outcome: NSDUH yes/no items code 1 = yes, 2 = no; skips/unknown -> NA
yraw <- raw[[v(v_y)]]
say("outcome ", v_y, " raw codes: ", paste(names(table(yraw)), table(yraw), sep = ":", collapse = "  "))
y <- fifelse(yraw == 1, 1L, fifelse(yraw %in% c(0, 2), 0L, NA_integer_))
d <- data.table(y = y, w = raw[[v(v_w)]], str = raw[[v(v_str)]],
                psu = paste(raw[[v(v_str)]], raw[[v(v_psu)]], sep = "_"),
                year = if (!is.na(v_year)) raw[[v(v_year)]] else NA_integer_)
for (nm in names(pred_vars)) set(d, j = nm, value = raw[[v(pred_vars[[nm]])]])
raw_age <- if (!is.na(v_age)) raw[[v(v_age)]] else NULL
rm(raw); invisible(gc())
## adults only (age category 1 = 12-17 in catag6/catage; 1-3 in catag7)
if (!is.na(v_age)) { a <- raw_age; youth <- if (tolower(v_age) == "catag7") a %in% 1:3 else a == 1
                     d <- d[!youth] }
d <- d[!is.na(y) & !is.na(w) & w > 0]                       # adults with a valid answer
say("weight used: ", v_w, " | outcome: ", v_y, " | strata/PSU: ", v_str, "/", v_psu)
say("analytic sample: ", nrow(d), " adults; weighted prevalence of attempt = ",
    sprintf("%.3f%%", 100 * sum(d$w * d$y) / sum(d$w)), " (unweighted cases: ", sum(d$y), ")")

## predictor coding: few distinct values -> categorical (NSDUH special codes such
## as 85/94/97/98/99 become their own level = an explicit "missing" category);
## many values -> numeric with special codes set to NA, median-filled + indicator
for (nm in names(pred_vars)) {
  x <- d[[nm]]
  if (uniqueN(x) <= 15) { x <- as.character(x); x[is.na(x)] <- "missing"; set(d, j = nm, value = factor(x)) }
  else { bad <- is.na(x) | x >= 85; if (any(bad)) set(d, j = paste0(nm, "_miss"), value = as.integer(bad))
         x[bad] <- median(x[!bad]); set(d, j = nm, value = as.numeric(x)) }
}
FEATS <- setdiff(names(d), c("y", "w", "str", "psu", "year"))

## temporal split (deployment-realistic): train on earlier years, test on the latest
if (!all(is.na(d$year)) && uniqueN(d$year) > 1) {
  test_year <- max(d$year, na.rm = TRUE)
  d[, set := fifelse(year == test_year, "test", "train")]
  say("temporal split: train = ", paste(sort(unique(d[set == "train", year])), collapse = ","),
      "; test = ", test_year)
} else {                                                     # fallback: split whole PSUs
  ps <- unique(d$psu); te <- sample(ps, round(0.3 * length(ps)))
  d[, set := fifelse(psu %in% te, "test", "train")]
  say("no survey-year column found: 30% of PSUs held out as the test set")
}
tr <- d[set == "train"]; te <- d[set == "test"]

desc <- d[, .(n = .N, cases = sum(y), weighted_prev_pct = round(100 * sum(w * y) / sum(w), 3)), by = set]
print(desc); fwrite(desc, file.path(out_dir, "table1_sample.csv"))
fwrite(data.table(role = names(pred_vars), variable = pred_vars), file.path(out_dir, "table0_variables.csv"))

## =====================================================================
## 2. METHODS
## =====================================================================
clip <- function(p, e = 1e-6) pmin(pmax(p, e), 1 - e)
wmean <- function(x, w) sum(w * x) / sum(w)

## weighted pool-adjacent-violators (isotonic regression), nonparametric calibration
pava_w <- function(y, w) {
  n <- length(y); val <- numeric(n); wt <- numeric(n); cnt <- integer(n); k <- 0L
  for (i in seq_len(n)) {
    k <- k + 1L; val[k] <- y[i]; wt[k] <- w[i]; cnt[k] <- 1L
    while (k > 1L && val[k - 1L] > val[k]) {
      tw <- wt[k - 1L] + wt[k]
      val[k - 1L] <- (wt[k - 1L] * val[k - 1L] + wt[k] * val[k]) / tw
      wt[k - 1L] <- tw; cnt[k - 1L] <- cnt[k - 1L] + cnt[k]; k <- k - 1L
    }
  }
  rep(val[1:k], cnt[1:k])
}
iso_map <- function(p, y, w) {                     # returns a monotone calibration function
  o <- order(p); f <- pava_w(y[o], w[o]); x <- p[o]
  u <- !duplicated(x, fromLast = TRUE)
  xs <- x[u]; fs <- f[u]
  function(newp) clip(approx(xs, fs, xout = newp, method = "constant", rule = 2, f = 0)$y)
}

## folds by PSU (cross-fitting never splits a cluster)
psu_folds <- function(psu, K) { u <- unique(psu); f <- sample(rep_len(1:K, length(u))); f[match(psu, u)] }

## TEACHER: probability forest with survey weights, cross-fitted -> calibrated
fit_teacher <- function(trn, tst, ntree = N_TREES) {
  fold <- psu_folds(trn$psu, K_FOLDS); oof <- numeric(nrow(trn))
  X <- as.data.frame(trn[, ..FEATS]); Y <- factor(trn$y, levels = 0:1)
  for (k in 1:K_FOLDS) {
    i <- fold == k
    f <- ranger(x = X[!i, , drop = FALSE], y = Y[!i], probability = TRUE, num.trees = ntree,
                min.node.size = 50, case.weights = trn$w[!i] / sum(trn$w[!i]),
                num.threads = N_THREADS, seed = SEED + k)
    oof[i] <- predict(f, X[i, , drop = FALSE], num.threads = N_THREADS)$predictions[, "1"]
  }
  full <- ranger(x = X, y = Y, probability = TRUE, num.trees = ntree, min.node.size = 50,
                 case.weights = trn$w / sum(trn$w), num.threads = N_THREADS, seed = SEED)
  raw_te <- predict(full, as.data.frame(tst[, ..FEATS]), num.threads = N_THREADS)$predictions[, "1"]
  cal <- iso_map(oof, trn$y, trn$w)                  # isotonic map learned out of fold
  list(oof = cal(oof), test = cal(raw_te), raw_test = raw_te, fold = fold, cal = cal, full = full)
}

## TEACHER 2: gradient-boosted trees (xgboost), survey-weighted, same PSU folds.
## xgb.cv with those folds gives out-of-fold predictions AND chooses the number of
## rounds by early stopping on out-of-fold log loss -- no tuning on the test year.
## Nonparametric like the forest (trees), but fits additively and sequentially, so it
## usually ranks rare cases better than a forest. CPU "hist" is used: at ~94k rows x ~60
## columns a GPU gives no meaningful speed-up and would change nothing in the results.
xgb_best <- function(cv) { b <- cv$best_iteration; if (is.null(b)) b <- cv$early_stop$best_iteration; b }
xgb_oof  <- function(cv) { p <- cv$pred; if (is.null(p)) p <- cv$cv_predict$pred; p }
fit_gbm_teacher <- function(Xtr, Xte, yv, w, fold) {
  dtr <- xgb.DMatrix(Xtr, label = yv, weight = w / mean(w))
  par <- list(objective = "binary:logistic", eval_metric = "logloss", eta = 0.05, max_depth = 4,
              min_child_weight = 5, subsample = 0.8, colsample_bytree = 0.8,
              nthread = N_THREADS)               # xgboost R uses set.seed(), not a seed parameter
  par <- c(par, gbm_device_par())
  folds <- lapply(sort(unique(fold)), function(k) which(fold == k))
  cv <- xgb.cv(params = par, data = dtr, nrounds = GBM_MAXROUNDS, folds = folds,
               early_stopping_rounds = 50, prediction = TRUE, verbose = 0)
  nb <- xgb_best(cv); oof <- xgb_oof(cv)
  if (is.null(nb) || is.null(oof)) stop("xgboost version not recognised: update the xgboost package")
  full <- xgb.train(params = par, data = dtr, nrounds = nb, verbose = 0)
  raw_te <- predict(full, xgb.DMatrix(Xte))
  cal <- iso_map(oof, yv, w)                       # same isotonic calibration as the forest
  list(oof = cal(oof), test = cal(raw_te), raw_test = raw_te, rounds = nb)
}

## STUDENT: sparse logistic score (lasso) fitted to hard or soft targets
mm <- function(dt, ref = NULL) {
  X <- sparse.model.matrix(~ . , data = as.data.frame(dt[, ..FEATS]))[, -1, drop = FALSE]
  if (!is.null(ref)) {                               # align columns with the training matrix
    miss <- setdiff(ref, colnames(X))
    if (length(miss)) X <- cbind(X, Matrix(0, nrow(X), length(miss), dimnames = list(NULL, miss), sparse = TRUE))
    X <- X[, ref, drop = FALSE]
  }
  X
}
fit_student <- function(X, target, w, foldid) {      # target = 0/1 or a probability
  Ym <- cbind(1 - target, target)                     # glmnet: 2nd column = event
  cv <- cv.glmnet(X, Ym, weights = w / mean(w), family = "binomial", alpha = 1,
                  foldid = foldid, type.measure = "deviance")
  cv
}
link <- function(cv, X) as.numeric(predict(cv, newx = X, s = "lambda.1se", type = "link"))
## calibration-in-the-large: shift the intercept so the weighted mean risk = target
shift_to <- function(eta, w, target) {
  f <- function(c) wmean(plogis(eta + c), w) - target
  uniroot(f, c(-15, 15), tol = 1e-8)$root
}

## all comparison methods, trained on `trn`, scored on `tst`
run_methods <- function(trn, tst, ntree = N_TREES) {
  Xtr <- mm(trn); Xte <- mm(tst, ref = colnames(Xtr))
  w <- trn$w; yv <- trn$y; prev_w <- wmean(yv, w)
  teach <- fit_teacher(trn, tst, ntree)
  foldid <- teach$fold
  gbm <- fit_gbm_teacher(Xtr, Xte, yv, w, foldid)
  P <- list(Teacher_RF_raw = teach$raw_test,          # ranking before calibration (isotonic creates ties)
            Teacher_RF_calibrated = teach$test,
            Teacher_GBM_raw = gbm$raw_test,
            Teacher_GBM_calibrated = gbm$test)

  ## 1. no correction (hard labels, survey weights)
  s <- fit_student(Xtr, yv, w, foldid); P$Student_hard <- plogis(link(s, Xte))
  ## 2. class weights (weighted classes made equal)
  cw <- ifelse(yv == 1, sum(w) / (2 * sum(w[yv == 1])), sum(w) / (2 * sum(w[yv == 0])))
  s <- fit_student(Xtr, yv, w * cw, foldid); eta_cw_te <- link(s, Xte); eta_cw_tr <- link(s, Xtr)
  P$ClassWeights <- plogis(eta_cw_te)
  ## 3. class weights + prior (intercept) recalibration -- the fair "fixed" version
  P$ClassWeights_recal <- plogis(eta_cw_te + shift_to(eta_cw_tr, w, prev_w))
  ## 4. random undersampling of negatives to 1:1
  pos <- which(yv == 1); neg <- sample(which(yv == 0), length(pos))
  idx <- c(pos, neg)
  s <- fit_student(Xtr[idx, ], yv[idx], w[idx], foldid[idx]); P$Undersample <- plogis(link(s, Xte))
  ## 5. random oversampling of positives to balance
  idx <- c(seq_along(yv), sample(pos, length(yv) - 2 * length(pos), replace = TRUE))
  s <- fit_student(Xtr[idx, ], yv[idx], w[idx], foldid[idx]); P$Oversample <- plogis(link(s, Xte))
  ## 6+. distillation from each calibrated, cross-fitted teacher (SW-CKD)
  kd_model <- list()
  for (tch in c("RF", "GBM")) {
    t_oof <- if (tch == "RF") teach$oof else gbm$oof
    for (Tt in TEMPS) {
      soft <- clip(plogis(qlogis(clip(t_oof)) / Tt))
      s <- fit_student(Xtr, soft, w, foldid)
      eta_te <- link(s, Xte); eta_tr <- link(s, Xtr)
      P[[paste0("KD_", tch, "_T", Tt)]] <- plogis(eta_te)                                  # plain distillation
      P[[paste0("SWCKD_", tch, "_T", Tt)]] <- plogis(eta_te + shift_to(eta_tr, w, prev_w))  # + prior correction
      if (Tt == TEMPS[1]) kd_model[[tch]] <- s
    }
  }
  list(P = lapply(P, clip), kd_model = kd_model, Xcols = colnames(Xtr), teacher = teach, gbm = gbm)
}

## =====================================================================
## 3. SURVEY-WEIGHTED PERFORMANCE MEASURES (empirical, distribution-free)
## =====================================================================
w_auc <- function(p, y, w) {
  a <- data.table(p, wp = w * y, wn = w * (1 - y))[, .(wp = sum(wp), wn = sum(wn)), by = p][order(p)]
  below <- cumsum(a$wn) - a$wn
  sum(a$wp * (below + 0.5 * a$wn)) / (sum(a$wp) * sum(a$wn))
}
w_ap <- function(p, y, w) {                           # area under the precision-recall curve
  a <- data.table(p, wp = w * y, wn = w * (1 - y))[, .(wp = sum(wp), wn = sum(wn)), by = p][order(-p)][wp + wn > 0]
  prec <- cumsum(a$wp) / (cumsum(a$wp) + cumsum(a$wn))
  sum(a$wp * prec) / sum(a$wp)
}
w_capture <- function(p, y, w, top = 0.05) {          # share of attempts in the top 5% of risk
  o <- order(-p); cw <- cumsum(w[o]) / sum(w); flag <- o[cw <= top]
  sum(w[flag] * y[flag]) / sum(w * y)
}
w_nb <- function(p, y, w, pt) {                       # decision-curve net benefit
  f <- p >= pt; W <- sum(w)
  sum(w[f] * y[f]) / W - sum(w[f] * (1 - y[f])) / W * pt / (1 - pt)
}
cal_fit <- function(p, y, w) {                         # weighted logistic recalibration
  lp <- qlogis(clip(p)); ww <- w / mean(w)
  sl <- tryCatch(coef(suppressWarnings(glm(y ~ lp, family = quasibinomial, weights = ww)))[2], error = function(e) NA)
  it <- tryCatch(coef(suppressWarnings(glm(y ~ 1, offset = lp, family = quasibinomial, weights = ww)))[1], error = function(e) NA)
  c(cal_intercept = unname(it), cal_slope = unname(sl))
}
metrics <- function(p, y, w, prev) {
  k <- w > 0; p <- p[k]; y <- y[k]; w <- w[k]   # bootstrap gives weight 0 to undrawn PSUs: drop them
  c(AUROC = w_auc(p, y, w), AUPRC = w_ap(p, y, w),
    O_E = sum(w * y) / sum(w * p), Brier = wmean((y - p)^2, w),
    cal_fit(p, y, w),
    capture_top5 = w_capture(p, y, w),
    NB_at_2xprev = w_nb(p, y, w, 2 * prev), NB_at_5xprev = w_nb(p, y, w, 5 * prev))
}

## ---- figure helpers: method families and the key methods shown in the simulation plots
family <- function(m) fcase(grepl("^Teacher", m), "Teacher (forest / boosting)",
                            m == "Student_hard", "Lasso, no correction",
                            m == "ClassWeights_recal", "Imbalance fix + recalibration",
                            m %in% c("ClassWeights", "Undersample", "Oversample"), "Imbalance fix",
                            grepl("_T1$", m), "Distilled student, T = 1",
                            grepl("^SWCKD", m), "Distilled, T > 1 + prior correction",
                            default = "Distilled, T > 1, uncorrected")
FAM_COL <- c("Teacher (forest / boosting)" = "#999999", "Lasso, no correction" = "#000000",
             "Imbalance fix" = "#D55E00", "Imbalance fix + recalibration" = "#E69F00",
             "Distilled student, T = 1" = "#0072B2", "Distilled, T > 1 + prior correction" = "#56B4E9",
             "Distilled, T > 1, uncorrected" = "#CC79A7")
KEY <- c(Student_hard = "Lasso, no correction", ClassWeights = "Class weights",
         ClassWeights_recal = "Class weights + recalibration", Oversample = "Oversampling",
         Teacher_GBM_raw = "Boosted teacher", KD_RF_T1 = "Distilled from forest (T = 1)",
         KD_GBM_T1 = "Distilled from boosting (T = 1)")
KEY_COL <- setNames(c("#000000", "#D55E00", "#E69F00", "#CC79A7", "#999999", "#0072B2", "#56B4E9"), KEY)

## Rao-Wu bootstrap of PSUs within strata (design-based), paired across methods
rw_multipliers <- function(str, psu) {
  u <- unique(data.table(str, psu))
  m <- u[, { n_h <- .N; take <- sample(psu, max(n_h - 1, 1), replace = TRUE)
             .(psu = psu, mult = (n_h / max(n_h - 1, 1)) * tabulate(match(take, psu), n_h)) }, by = str]
  m$mult[match(psu, m$psu)]
}

## =====================================================================
## 4. REAL-DATA ANALYSIS (temporal hold-out)          MODE = full | real
## =====================================================================
cache_file <- file.path(out_dir, "truth_cache.rds")
if (MODE %in% c("full", "real")) {
  say("fitting teacher + students on ", nrow(tr), " training adults (", N_TREES, " trees) ...")
  t0 <- Sys.time()
  R <- run_methods(tr, te)
  say("models fitted in ", round(difftime(Sys.time(), t0, units = "mins"), 1), " min")
  prev_te <- wmean(te$y, te$w)
  res <- rbindlist(lapply(names(R$P), function(m) as.data.table(as.list(c(method = m,
            round(metrics(R$P[[m]], te$y, te$w, prev_te), 4))))))
  print(res)

  say("design-based bootstrap (", B_BOOT, " reps) ...")
  boot <- rbindlist(lapply(1:B_BOOT, function(b) {
    wb <- te$w * rw_multipliers(te$str, te$psu)
    rbindlist(lapply(names(R$P), function(m) as.data.table(as.list(c(b = b,
       metrics(R$P[[m]], te$y, wb, prev_te)))) [, method := m]))
  }))
  num <- setdiff(names(boot), c("b", "method"))
  say("bootstrap draws with a missing metric: ", sum(!complete.cases(boot[, ..num])), " (should be 0)")
  ci <- boot[, lapply(.SD, function(x) sprintf("[%.3f, %.3f]", quantile(x, .025, na.rm = TRUE), quantile(x, .975, na.rm = TRUE))),
             by = method, .SDcols = num]
  fwrite(res, file.path(out_dir, "table2_test_metrics.csv"))
  fwrite(ci,  file.path(out_dir, "table2b_test_metrics_95CI.csv"))
  fwrite(boot, file.path(out_dir, "boot_draws.csv"))

  ## paired differences vs distillation at T = 1 (same bootstrap draws)
  ref <- paste0("SWCKD_GBM_T", TEMPS[1])           # reference: student distilled from the boosted teacher
  dif <- merge(boot[method != ref], boot[method == ref, c("b", num), with = FALSE], by = "b", suffixes = c("", ".ref"))
  dif <- rbindlist(lapply(num, function(k) dif[, .(metric = k,
            diff_vs_SWCKD = round(mean(get(k) - get(paste0(k, ".ref")), na.rm = TRUE), 4),
            lo = round(quantile(get(k) - get(paste0(k, ".ref")), .025, na.rm = TRUE), 4),
            hi = round(quantile(get(k) - get(paste0(k, ".ref")), .975, na.rm = TRUE), 4)), by = method]))
  fwrite(dif, file.path(out_dir, "table3_paired_differences_vs_SWCKD.csv"))

  ## interpretable student: nonzero coefficients (odds ratios)
  say("boosted teacher: ", R$gbm$rounds, " rounds chosen by early stopping")
  cft <- rbindlist(lapply(names(R$kd_model), function(tch) {
    cf <- as.matrix(coef(R$kd_model[[tch]], s = "lambda.1se")); cf <- cf[cf[, 1] != 0, , drop = FALSE]
    say("student distilled from ", tch, " uses ", nrow(cf) - 1, " of ", length(R$Xcols), " candidate terms")
    data.table(teacher = tch, term = rownames(cf), log_odds = round(cf[, 1], 3), odds_ratio = round(exp(cf[, 1]), 2))[order(-abs(log_odds))]
  }))
  fwrite(cft, file.path(out_dir, "table4_student_score_coefficients.csv"))

  ## figures: calibration (weighted, risk deciles) and detection-calibration trade-off
  cal_dt <- rbindlist(lapply(names(R$P), function(m) {
    p <- R$P[[m]]; g <- cut(rank(p, ties.method = "first"), 10, labels = FALSE)
    data.table(method = m, p = p, y = te$y, w = te$w, g = g)[, .(pred = wmean(p, w), obs = pmax(wmean(y, w), 1e-5)), by = .(method, g)]
  }))
  p1 <- ggplot(cal_dt, aes(pred * 100, obs * 100)) + geom_abline(linetype = 2) + geom_line() + geom_point() +
    facet_wrap(~ method, nrow = 3) + scale_x_log10() + scale_y_log10() +
    labs(x = "Mean predicted risk (%, log scale)", y = "Observed weighted rate (%, log scale)",
         title = "Calibration on the held-out survey year (deciles of predicted risk)") + theme_bw()
  figure("fig1_calibration", p1, w = 16, h = 6)
  ## fig2: one row per method, two panels (detection | calibration), 95% design-based CIs
  est <- melt(res[, .(method, AUPRC = as.numeric(AUPRC), `log2(O/E)` = log2(as.numeric(O_E)))],
              id.vars = "method", variable.name = "metric", value.name = "est")
  bci <- melt(boot[, .(b, method, AUPRC, `log2(O/E)` = log2(O_E))], id.vars = c("b", "method"),
              variable.name = "metric")[, .(lo = quantile(value, .025, na.rm = TRUE),
                                            hi = quantile(value, .975, na.rm = TRUE)), by = .(method, metric)]
  f2 <- merge(est, bci, by = c("method", "metric"))
  ord <- res[order(as.numeric(AUPRC)), method]
  f2[, method := factor(method, levels = ord)][, fam := family(as.character(method))]
  ref_line <- data.table(metric = factor("log2(O/E)", levels = levels(f2$metric)), x = 0)
  p2 <- ggplot(f2, aes(est, method, colour = fam)) +
    geom_vline(data = ref_line, aes(xintercept = x), linetype = 2, colour = "grey40") +
    geom_errorbar(aes(xmin = lo, xmax = hi), width = 0.3, orientation = "y") + geom_point(size = 2.2) +
    facet_wrap(~ metric, scales = "free_x",
               labeller = as_labeller(c(AUPRC = "Detection: weighted AUPRC (higher is better)",
                                        `log2(O/E)` = "Calibration: log2(observed / expected)  (0 = calibrated)"))) +
    scale_colour_manual(values = FAM_COL, name = NULL) +
    labs(x = NULL, y = NULL, title = "Held-out year 2023: detection and calibration (95% design-based CIs)") +
    theme_bw() + theme(legend.position = "bottom") + guides(colour = guide_legend(nrow = 2))
  figure("fig2_tradeoff", p2, w = 12, h = 7)

  ## ---- the three "true" risk functions for the plasmode simulation, all LEARNED from NSDUH:
  ##  forest   = the calibrated, cross-fitted random forest (interactions, step-shaped)
  ##  boosted  = the calibrated, cross-fitted boosted trees (interactions, sharper)
  ##  additive = a cross-fitted lasso logistic on the real outcome (smooth, no interactions)
  ## Using all three removes "home advantage": each truth favours a different kind of
  ## learner. A method has to do well under all of them.
  Xtr0 <- mm(tr); Xte0 <- mm(te, ref = colnames(Xtr0)); fold0 <- R$teacher$fold
  s0 <- fit_student(Xtr0, tr$y, tr$w, fold0); lam <- s0$lambda.min
  add_oof <- numeric(nrow(tr))
  for (k in 1:K_FOLDS) {
    i <- fold0 == k
    g <- glmnet(Xtr0[!i, ], cbind(1 - tr$y[!i], tr$y[!i]), weights = tr$w[!i] / mean(tr$w[!i]),
                family = "binomial", lambda = s0$lambda)
    add_oof[i] <- as.numeric(predict(g, Xtr0[i, , drop = FALSE], s = lam, type = "response"))
  }
  truth <- list(forest   = list(tr = R$teacher$oof, te = R$P$Teacher_RF_calibrated),
                boosted  = list(tr = R$gbm$oof,     te = R$P$Teacher_GBM_calibrated),
                additive = list(tr = clip(add_oof),
                                te = clip(as.numeric(predict(s0, Xte0, s = lam, type = "response")))))
  saveRDS(truth, cache_file)
  say("saved the three learned risk functions to ", basename(cache_file))
}

## =====================================================================
## 5. PLASMODE SIMULATION: real NSDUH covariates and survey weights, risk
##    function learned from NSDUH (no invented distribution), prevalence
##    shifted on the logit scale; true risk known.   MODE = full | sim
## =====================================================================
grid <- CJ(truth = SIM_TRUTH, prev = SIM_PREV, sorted = FALSE)
grid[, cell := .I]
if (MODE %in% c("full", "sim")) {
  if (!file.exists(cache_file)) stop("Run MODE = real first: ", cache_file, " is missing.")
  truth <- readRDS(cache_file)
  ## which (cell, replication) pairs this run does: all of them on the desktop,
  ## one chunk of one cell per array task on Anvil
  jobs <- grid[, .(rep = 1:SIM_REPS), by = .(cell, truth, prev)]
  if (!is.na(TASK_ID)) {
    jobs[, chunk := (rep - 1) %/% SIM_CHUNK]
    jobs[, task := .GRP, by = .(cell, chunk)]
    jobs <- jobs[task == TASK_ID]
    if (!nrow(jobs)) stop("array task ", TASK_ID, " has no work; max task = ",
                          grid[, .N] * ceiling(SIM_REPS / SIM_CHUNK))
  }
  say("plasmode simulation: ", nrow(jobs), " replications (", paste(unique(jobs$truth), collapse = ","),
      "; prevalence ", paste(unique(jobs$prev), collapse = ","), ")")
  sim <- list()
  for (j in seq_len(nrow(jobs))) {
    tt <- jobs$truth[j]; pv <- jobs$prev[j]; r <- jobs$rep[j]; cl <- jobs$cell[j]
    true_tr <- truth[[tt]]$tr; true_te <- truth[[tt]]$te
    c_shift <- shift_to(qlogis(true_tr), tr$w, pv)
    set.seed(SEED + 100000 * cl + r); t1 <- proc.time()[["elapsed"]]   # same stream however tasks are split
    itr <- sample(nrow(tr), min(SIM_NTRAIN, nrow(tr)), replace = TRUE)
    ite <- sample(nrow(te), min(SIM_NTEST, nrow(te)), replace = TRUE)
    strn <- copy(tr[itr]); stst <- copy(te[ite])
    rtr <- plogis(qlogis(true_tr[itr]) + c_shift); rte <- plogis(qlogis(true_te[ite]) + c_shift)
    strn[, y := rbinom(.N, 1, rtr)]; stst[, y := rbinom(.N, 1, rte)]
    if (sum(strn$y) < 20) { say("  too few events, skipping rep"); next }
    out <- tryCatch(run_methods(strn, stst, ntree = max(100, N_TREES / 2)),
                    error = function(e) { say("  rep failed: ", conditionMessage(e)); NULL })
    if (is.null(out)) next
    for (m in names(out$P)) {
      p <- out$P[[m]]
      sim[[length(sim) + 1]] <- data.table(truth = tt, prev = pv, rep = r, method = m,
        events_train = sum(strn$y),
        true_O_E = sum(stst$w * rte) / sum(stst$w * p),          # calibration against TRUE risk
        rmse_risk = sqrt(wmean((p - rte)^2, stst$w)),            # accuracy of the risk itself
        AUROC = w_auc(p, stst$y, stst$w), AUPRC = w_ap(p, stst$y, stst$w),
        capture_top5 = w_capture(p, stst$y, stst$w),
        null_model = as.integer(uniqueN(round(p, 12)) == 1),    # lasso shrank everything to the intercept
        secs = proc.time()[["elapsed"]] - t1)
    }
    say(sprintf("  truth %s, prevalence %.3f, rep %d done (%.0f s)", tt, pv, r, proc.time()[["elapsed"]] - t1))
  }
  sim <- rbindlist(sim)
  fwrite(sim, file.path(out_dir, if (is.na(TASK_ID)) "sim_raw.csv" else sprintf("sim_raw_%03d.csv", TASK_ID)))
  secs_rep <- if (nrow(sim)) sim[, .(s = secs[1]), by = .(truth, prev, rep)][, mean(s)] else NA
} else secs_rep <- NA

## ---------------- summary of the simulation (desktop: right away; Anvil: MODE = combine)
if (MODE %in% c("full", "combine")) {
  files <- list.files(out_dir, "^sim_raw.*\\.csv$", full.names = TRUE)
  if (length(files)) {
    sim <- unique(rbindlist(lapply(files, fread)))
    mc  <- function(x) sd(x) / sqrt(length(x))                    # Monte Carlo standard error
    ss <- sim[, .(n = .N, events_train = mean(events_train),
                  true_O_E = mean(true_O_E), true_O_E_mcse = mc(true_O_E),
                  rmse_risk = mean(rmse_risk), AUROC = mean(AUROC), AUROC_mcse = mc(AUROC),
                  AUPRC = mean(AUPRC), AUPRC_mcse = mc(AUPRC), capture_top5 = mean(capture_top5),
                  null_model_rate = mean(null_model)), by = .(truth, prev, method)]
    fwrite(ss, file.path(out_dir, "table5_simulation_summary.csv")); print(ss)
    ## figures show the 7 key methods (all methods stay in table5)
    ks <- ss[method %in% names(KEY)][, lab := factor(KEY[method], levels = KEY)]
    ks[, truth := factor(truth, levels = intersect(c("forest", "boosted", "additive"), unique(truth)),
                         labels = paste("True risk:", intersect(c("forest", "boosted", "additive"), unique(truth))))]
    p3 <- ggplot(ks, aes(factor(prev * 100), log2(true_O_E), colour = lab, group = lab)) +
      geom_hline(yintercept = 0, linetype = 2) + geom_line() + geom_point(size = 2) + facet_wrap(~ truth) +
      geom_errorbar(aes(ymin = log2(pmax(true_O_E - 1.96 * true_O_E_mcse, 1e-3)), ymax = log2(true_O_E + 1.96 * true_O_E_mcse)), width = 0.1) +
      scale_colour_manual(values = KEY_COL, name = NULL) +
      labs(x = "True prevalence (%)", y = "log2(true / predicted risk)  (0 = calibrated)",
           title = "Plasmode simulation: calibration against the true risk (bars: +/- 1.96 MCSE)") +
      theme_bw() + theme(legend.position = "bottom") + guides(colour = guide_legend(nrow = 2))
    figure("fig3_sim_calibration", p3, w = 11, h = 5.5)
    ## AUPRC relative to the plain lasso: removes the prevalence scale so gaps are visible
    base <- ss[method == "Student_hard", .(truth, prev, base = AUPRC)]
    ks4 <- merge(ss[method %in% setdiff(names(KEY), "Student_hard")], base, by = c("truth", "prev"))
    ks4[, `:=`(rel = AUPRC / base, lab = factor(KEY[method], levels = KEY))]
    ks4[, truth := factor(truth, levels = intersect(c("forest", "boosted", "additive"), unique(truth)),
                          labels = paste("True risk:", intersect(c("forest", "boosted", "additive"), unique(truth))))]
    p4 <- ggplot(ks4, aes(factor(prev * 100), rel, colour = lab, group = lab)) +
      geom_hline(yintercept = 1, linetype = 2) + geom_line() + geom_point(size = 2) + facet_wrap(~ truth) +
      scale_y_log10() + scale_colour_manual(values = KEY_COL, name = NULL) +
      labs(x = "True prevalence (%)", y = "AUPRC relative to the plain lasso (log scale; 1 = same)",
           title = "Plasmode simulation: rare-class detection gain over the plain lasso") +
      theme_bw() + theme(legend.position = "bottom") + guides(colour = guide_legend(nrow = 2))
    figure("fig4_sim_auprc", p4, w = 11, h = 5.5)
  }
}

## ---------------- timing for scaling to HPC
tm <- c(sprintf("mode: %s; total run time: %.1f min", MODE, as.numeric(difftime(Sys.time(), T_START, units = "mins"))),
        sprintf("mean seconds per simulation replication (%d threads, n_train = %d): %.1f", N_THREADS, SIM_NTRAIN, secs_rep),
        sprintf("training adults: %d; test adults: %d", nrow(tr), nrow(te)))
if (is.na(TASK_ID)) writeLines(tm, file.path(out_dir, paste0("timing_", MODE, ".txt"))); for (x in tm) say(x)
if (is.na(TASK_ID)) writeLines(capture.output(sessionInfo()), file.path(out_dir, "sessionInfo.txt"))
say("DONE (", MODE, "). Output folder: ", out_dir)
