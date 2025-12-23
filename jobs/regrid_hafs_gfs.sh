#!/bin/bash

set -x -u -e -o pipefail

source "$INSTALLDIR/parm/paths.sh"
source "$INSTALLDIR/scripts/grabNpost.sh"

set +x
load_modules read
set -x

set_vars_for_cycle "$ATIME" "$WORKDIR" "$OUTDIR" "$INSTALLDIR"
cd "$workdir" # workdir is set in set_vars_for_cycle to $WORKDIR

ulimit -s unlimited

link_downloaded_files
wgrib2_inventory
make_cmdfile
run_cmdfile
combine_files

echo normal completion
