#!/bin/bash
#SBATCH -A cis260991-gpu
#SBATCH -p gpu
#SBATCH -N 1
#SBATCH -n 1
#SBATCH --gpus-per-node=1
#SBATCH -c 16
#SBATCH --mem=48G
#SBATCH -t 02:00:00
#SBATCH -J kd_sim_gpu
#SBATCH -o logs/sim_gpu_%A_%a.out
#SBATCH --array=1-120%40
# 3 truths x 5 prevalences = 15 cells; 200 reps per cell, 25 per task -> 120 tasks, 1 GPU each.
# Set -t from the pilot: 25 x (seconds per rep) x 1.5.
module load modtree/cpu
module load r/4.4.1
cd /home/x-sbuaka/kd_nsduh
export KD_OUT=$SCRATCH/kd_nsduh KD_NTREES=500 KD_TEMPS=1,1.5,2 KD_DEVICE=cuda
export KD_TRUTH=forest,boosted,additive KD_PREV=0.005,0.01,0.02,0.05,0.10
export KD_MODE=sim KD_REPS=200 KD_CHUNK=25 KD_NTRAIN=94391 KD_NTEST=45133
if [ -f $KD_OUT/$(printf "sim_raw_%03d.csv" $SLURM_ARRAY_TASK_ID) ]; then echo "already done"; exit 0; fi
Rscript kd_nsduh.R
