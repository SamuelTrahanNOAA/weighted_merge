#! /bin/bash --login

module load rocoto
cd /scratch3/BMC/gsd-fv3-dev/role.rtgsd-fv3-dev/merge-hafs-and-gfs/use-copygb/rocoto
rocotorun -w workflow.xml -d workflow.db -c 202509110000:202602010000
