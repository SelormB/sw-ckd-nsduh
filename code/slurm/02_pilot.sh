#!/bin/bash
#SBATCH -A cis260991
#SBATCH -p shared
#SBATCH -N 1
#SBATCH -n 1
#SBATCH -c 16
#SBATCH --mem=48G
#SBATCH -t 01:30:00
#SBATCH -J kd_pilot
#SBATCH -o logs/pilot_%a.out
#SBATCH --array=1,15
# Times 2 full-size replications in the cheapest (forest, 0.5%) and costliest (additive, 10%) -- cell 15 cells.
module load r
cd /home/x-sbuaka/kd_nsduh
export KD_OUT=$SCRATCH/kd_nsduh KD_NTREES=500 KD_TEMPS=1,1.5,2
export KD_TRUTH=forest,boosted,additive KD_PREV=0.005,0.01,0.02,0.05,0.10
export KD_MODE=sim KD_REPS=2 KD_CHUNK=2 KD_NTRAIN=94391 KD_NTEST=45133
export KD_OUT=$SCRATCH/kd_nsduh_pilot
mkdir -p $KD_OUT && cp $SCRATCH/kd_nsduh/truth_cache.rds $SCRATCH/kd_nsduh/NSDUH_2021_2023_Tab.txt $KD_OUT/ 2>/dev/null
cp $SCRATCH/kd_nsduh/nsduh_2021_2023_tsv.zip $KD_OUT/
Rscript kd_nsduh.R
