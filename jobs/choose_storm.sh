#!/bin/bash

set -x -u -e -o pipefail

chosen_output="$OUTDIR/chosen_storm.txt"
chosen_pgrb2="$OUTDIR/chosen_input.txt"
stderr="$OUTDIR/chosen_storm_reasoning.txt"

# Redirect stdout and stderr to both the script's stderr and chosen_storm_reasoning.txt
( "$INSTALLDIR/scripts/choose_storm.sh" \
      "$chosen_output" "$chosen_pgrb2" \
      "$OUTDIR/message" "$OUTDIR" "$ATIME"
) 2>&1 | tee "$stderr" 1>&2

if [[ -s "$chosen_output" && -s "$chosen_pgrb2" ]] ; then
    set +x
    echo chosen storm is in "$chosen_output"
    echo reasoning is in "$stderr"
    echo normal completion
else
    set +x
    echo unexpected error while choosing a storm
    echo chosen storm output files: "$chosen_output"
    echo chosen storm input file: "$chosen_pgrb2"
    echo at least one was empty
    exit 1
fi
