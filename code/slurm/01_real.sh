#!/bin/bash
#SBATCH -A cis260991
#SBATCH -p shared
#SBATCH -N 1
#SBATCH -n 1
#SBATCH -c 16
#SBATCH --mem=48G
#SBATCH -t 03:00:00
#SBATCH -J kd_real
#SBATCH -o logs/real_%j.out
# Real-data analysis + 1000 design-based bootstrap reps + saves the two learned risk functions.
module load r
cd /home/x-sbuaka/kd_nsduh
export KD_OUT=$SCRATCH/kd_nsduh KD_NTREES=500 KD_TEMPS=1,1.5,2
export KD_TRUTH=forest,boosted,additive KD_PREV=0.005,0.01,0.02,0.05,0.10
export KD_MODE=real KD_BBOOT=1000
Rscript kd_nsduh.R
