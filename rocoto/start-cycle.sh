#! /bin/bash --login

module load rocoto
cd /scratch3/BMC/gsd-fv3-dev/role.rtgsd-fv3-dev/merge-hafs-and-gfs/use-copygb/rocoto
cycle=$( date +%Y%m%d )0000
yes | rocotoboot -w workflow.xml -d workflow.db -c "$cycle" -t make_directories
