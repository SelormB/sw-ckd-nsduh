#!/bin/bash
# Run on the LOGIN node, once. CRAN's xgboost is CPU-only; this installs the GPU (CUDA) build
# that the XGBoost project publishes for Linux R on its GitHub releases page.
module load r
module load cuda
cd /home/x-sbuaka/kd_nsduh
URL=$(curl -s https://api.github.com/repos/dmlc/xgboost/releases \
      | grep -o 'https://[^"]*xgboost_r_gpu_linux[^"]*\.tar\.gz' | head -n 1)
echo "GPU build found: $URL"
if [ -z "$URL" ]; then echo "No R GPU build listed -- check the xgboost releases page"; exit 1; fi
curl -L -o xgboost_r_gpu.tar.gz "$URL"
Rscript -e 'for (p in c("data.table","jsonlite")) if (!requireNamespace(p, quietly=TRUE)) install.packages(p, repos="https://cloud.r-project.org")'
R CMD INSTALL xgboost_r_gpu.tar.gz
Rscript -e 'cat("xgboost", as.character(packageVersion("xgboost")), "installed\n")'
