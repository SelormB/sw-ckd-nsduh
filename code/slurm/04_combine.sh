#!/bin/bash
#SBATCH -A cis260991
#SBATCH -p shared
#SBATCH -N 1
#SBATCH -n 1
#SBATCH -c 2
#SBATCH --mem=16G
#SBATCH -t 00:30:00
#SBATCH -J kd_combine
#SBATCH -o logs/combine_%j.out
module load modtree/cpu
module load r/4.4.1
cd /home/x-sbuaka/kd_nsduh
export KD_OUT=$SCRATCH/kd_nsduh KD_NTREES=500 KD_TEMPS=1,1.5,2
export KD_TRUTH=forest,boosted,additive KD_PREV=0.005,0.01,0.02,0.05,0.10
export KD_MODE=combine
Rscript kd_nsduh.R
