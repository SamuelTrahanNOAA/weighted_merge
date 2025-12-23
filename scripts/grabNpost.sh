#! /bin/sh

# This is a library of shell functions. It should be sourced, not executed.

load_modules() {
    local grib2_operations="${1:-no}"

    module purge

    if [[ "$grib2_operations" != "no" ]] ; then
        # This first load list was taken from upp
        module use /contrib/spack-stack/spack-stack-1.9.1/envs/ue-oneapi-2024.2.1/install/modulefiles/Core
        module use /scratch4/NAGAPE/epic/role-epic/modulefiles
        module load stack-oneapi/2024.2.1
        module load stack-intel-oneapi-mpi/2021.13
        module load jasper/2.0.32
        module load zlib/1.2.13
        module load libpng/1.6.37
        module load hdf5/1.14.3
        module load netcdf-c/4.9.2
        module load netcdf-fortran/4.6.1
        module load bacio/2.4.1
        module load crtm/2.4.0.1
        module load g2/3.5.1
        module load g2tmpl/1.13.0
        module load ip/5.1.0
        module load w3emc/2.10.0
        module load nemsio/2.5.4
        module load sigio/2.3.3
        module load wrf-io/1.2.0
        module load grib-util/1.4.0

        # Copygb2 won't run without g2c
        module load g2c/2.1.0

        # Use the system wgrib2 since the Spack version cannot read large jpeg-compressed records
        module load wgrib2/3.1.3
    fi

    module list
}

ls_s3() {
    "${aws_cli}" s3 ls --no-sign-request "$@"
}

cp_s3() {
    "${aws_cli}" s3 cp --no-sign-request "$@"
}

set_vars_for_cycle() {
    when=${1:-2025-06-16t12:00:00}
    workdir="$2"
    outdir="$3"
    homedir="$4"

    #    YYYY-MM-DDtHH:00:00
    #    0123456789012345678

    YYYY=${when:0:4}
    MM=${when:5:2}
    DD=${when:8:2}
    HH=${when:11:2}

    syndat_plus="/scratch3/HFIP/hwrfv3/noscrub/input/SYNDAT-PLUS/syndat_tcvitals.${YYYY}"

    gfs_0p25="gfs.t${HH}z.pgrb2.0p25.f000"
    gfs_0p25b="gfs.t${HH}z.pgrb2b.0p25.f000"
    combo_0p25="gfs.t${HH}z.both.0p25.f000"
    s3_gfs_0p25="s3://noaa-gfs-bdp-pds/gfs.${YYYY}${MM}${DD}/${HH}/atmos/${gfs_0p25}"
    s3_gfs_0p25b="s3://noaa-gfs-bdp-pds/gfs.${YYYY}${MM}${DD}/${HH}/atmos/${gfs_0p25b}"

    s3_message="s3://noaa-nws-hafs-pds/inphfsa/message"
    
    hafs_suffix=parent.atm.f000.grb2

    hfsa_dir="s3://noaa-nws-hafs-pds/hfsa/${YYYY}${MM}${DD}/${HH}/"
    hfsa_wildcard="*${YYYY}${MM}${DD}${HH}.hfsa.*${hafs_suffix}*"

    gfs="$combo_0p25"
    gfs_prefix="00x.$YYYY$MM$DD$HH.gfso"

    target_grid="40 6 0 0 0 0 0 0 6144 3072 0 0 89955162 0 48 -89955162 359941407 58594 1536 0" # T1536
    transition_pressure=100 # mbar; HAFS below this, fade to GFS above
}

download_hfsa_grib() {
    pushd "$outdir"
    cp_s3 --recursive --exclude "*" --include "$hfsa_wildcard" "$hfsa_dir" .
    popd
}

download_gfs_0p25() {
    pushd "$outdir"

    rm -f "gfs_0p25"
    rm -f "gfs_0p25b"

    cp_s3 "$s3_gfs_0p25" "$gfs_0p25"
    cp_s3 "$s3_gfs_0p25b" "$gfs_0p25b"

    popd
}

check_for_gfs_0p25() {
    set -xu
    ls_s3 "$s3_gfs_0p25" && ls_s3 "$s3_gfs_0p25b"
}

download_storm_messages() {
    pushd "$outdir"

    fail=no
    for id in $( seq 1 7 ) ; do
        cp_s3 "${s3_message}${id}" "message${id}"
        if [[ ! -s "message$id" ]] ; then
            echo "Download of message$id failed!" 1>&2
            fail=yes
        fi
    done

    popd

    if [[ "$fail" == yes ]] ; then
        return 1
    fi
}

inventory_file() {
    local file="$1"
    local short_inventory="$2"

    srun -n 1 wgrib2 -v "$file" > "${file}.wgrib2_v"

    cat "${file}.wgrib2_v" | sed -E 's,.*d=[0-9]+:,,g' | uniq | while read record ; do
        if [[ "$record" =~ "UGRD" ]] ; then
            # Always print U and V together
            echo "$record"
            echo "$record" | sed 's,UGRD U,VGRD V,g'
        elif [[ "$record" =~ "VGRD" ]] ; then
            : # Don't double-print VGRD
        else
            echo "$record"
        fi
    done | uniq > "$short_inventory"

}

link_downloaded_files() {
    local downloaded
    local copy
    ln -sf "$outdir"/*grb2* .

    export chosen_input=$( head -1 "$outdir/chosen_input.txt" )
    export chosen_prefix=$( echo "$chosen_input" | sed "s,.$hafs_suffix,,g" )
}

wgrib2_inventory() {
    cat "$gfs_0p25" "$gfs_0p25b" > "$combo_0p25"
    wgrib2 -v "${combo_0p25}" > "${combo_0p25}.wgrib2_v"

    if ! [[ "$chosen_input" =~ gfs ]] ; then
        if ( ls -1 "$chosen_input" > /dev/null ) ; then
            for hafs in "$chosen_input" ; do
                srun -n 1 wgrib2 -v "${hafs}" > "${hafs}.wgrib2_v"
            done
        fi
    fi
}

echo_commands() {
    local prefix="$1"
    cat "$homedir/scripts/cmdfile.sh" | \
      grep -v VGRD | \
      /usr/bin/env PREFIX="$prefix" ATIME="$YYYY-$MM-${DD}t${HH}:00:00" \
                   WORKDIR="$workdir" OUTDIR="$outdir" HOMEDIR="$homedir" \
        perl -ne '
          $d=sprintf("$ENV{PREFIX}%04d", $.);
          s/( +)/$1$d /;
          print "source $ENV{HOMEDIR}/scripts/grabNpost.sh; set_vars_for_cycle $ENV{ATIME} $ENV{WORKDIR} $ENV{OUTDIR} $ENV{HOMEDIR}; $_"
        '
}

make_cmdfile() {
    # Important:
    # Labels must lexically sort so GFS_ALONE comes before GFS_BACKUP
    # and GFS_MERGED to ensure records are ordered by pressure level

    # GFS_ALONE_ = all interp_gfs lines
    echo_commands GFS_ALONE_ < /dev/null | grep -v interp_both > gfs_alone_cmdfile

    # GFS_BACKUP = all interp_both lines, rewritten as interp_gfs
    echo_commands GFS_BACKUP_ < /dev/null | grep interp_both | sed 's,interp_both,interp_gfs ,g' > gfs_backup_cmdfile

    if [[ "$chosen_input" =~ gfs ]] ; then
        cat gfs_alone_cmdfile gfs_backup_cmdfile > cmdfile
    else
        # MERGED_ = all interp_both lines
        echo_commands MERGED_ < /dev/null | grep interp_both > merged_cmdfile
        cat gfs_alone_cmdfile gfs_backup_cmdfile merged_cmdfile > cmdfile
    fi

}

decide_field() {
    # Given a wgrib2 -v line, prints out the name of the per-field file it goes in.
    local record="$1"
    if ! [[ "$record" =~ :.*\ mb ]] ; then
        # 2D and surface fields go in SFC
        field=SFC
    elif [[ "$record" =~ GRD ]] ; then
        # U and V 3D share a file
        field=UVGRD
    else
        # All other fields go in their own file
        field=$( echo "$record" | sed -E 's,.*d=[0-9]+:,,g' | sed -E 's,[ :].*,,g' )
    fi
    echo $field
    echo "Field is '$field' for record '$record'" 1>&2
}

choose_weight() {
    local field="$1"

    if [[ "$field" =~ ([0-9]+)\ mb ]] ; then
        local pressure="${BASH_REMATCH[1]}"
        /usr/bin/env PRESSURE="$pressure" TRANSITION_PRESSURE="$transition_pressure" \
         perl -e '
            $p=$ENV{PRESSURE};
           if($p<1) {
             $p=1
           };
           print ((log($p)/log($ENV{TRANSITION_PRESSURE}))**2)
         '
    else
        echo -1
    fi
}

interp_record() {

    set -x -ue -o pipefail

    local label=$1 # unique string describing this action
    local record="$2" # one line from a wgrib2 -v dump
    local mode="$3" # gfs or both

    local localdir="$workdir/by-record/$label"
    local field=$( decide_field "$record" )
    local outfile="$workdir/by-field/${label}_${field}.grb2"
    local record_search=$( echo "$record" | sed -E 's,^[0-9]+:[0-9]+:,,g' | sed -E 's,[(){}*.+?\[-^-],.,g' | sed -E 's,[UV]GRD [UV],.GRD .,g' )

    local weight=$( choose_weight "$record" )

    rm -rf "$localdir"
    mkdir "$localdir"
    cd "$localdir"

    grep "$record_search" "$workdir/$gfs.wgrib2_v" | wgrib2 -i "$workdir/$gfs" -grib gfs.grb2

    # IP interpolation options
    # Bilinear = -i 0 or no -i option
    # Bicubic = -i 1
    # Nearest neighbor = -i 2
    # Budget = -i 3
    # Spectral = -i 4
    # Neighbor budget = -i 6 (is budget using only neighboring points)

    local opts=' '

    # if [[ "$field" == SFC ]] && ( echo "$record" | grep -iE 'cover|type|vegetation' > /dev/null ) ; then
    #     opts='-i 2'
    #     echo "Nearest neighbor $opts interp for $record"
    # elif [[ "$field" == SFC ]] && ( echo "$record" | grep -iE 'soil|canopy|snow|ice' > /dev/null ) ; then
    #     opts='-i 3'
    #     echo "Budget interp $opts for $record"
    # else
    #     opts='-i 0'
    #     echo "Bilinear interp $opts for $record"
    # fi

    # Force nearest neighbor for all records.
    # opts='-i 2'
    # echo "Override: nearest neighbor $opts for all records"

    if [[ "$field" == SFC ]] ; then
        opts='-i 2'
        echo "Nearest neighbor $opts for all surface fields"
    else
        opts=' '
        echo "Default interpolation for non-surface fields"
    fi

    if [[ "$mode" == both ]] ; then
        grep "$record_search" "$workdir/$chosen_input.wgrib2_v" | wgrib2 -i "$workdir/$chosen_input" -grib hafs.grb2
        if ( ! "$WEIGHTED_COPYGB_ROOT/bin/copygb2" $opts -w "$weight" -xg "$target_grid" -M gfs.grb2 hafs.grb2 interp.grb2 ) ; then
            echo "Copygb failed. Trying again."
            rm -f interp.grb2
            "$WEIGHTED_COPYGB_ROOT/bin/copygb2" $opts -w "$weight" -xg "$target_grid" -M gfs.grb2 hafs.grb2 interp.grb2
        fi
    else
        if ( ! "$WEIGHTED_COPYGB_ROOT/bin/copygb2" $opts -w "$weight" -xg "$target_grid" gfs.grb2 interp.grb2 ) ; then
            echo "Copygb failed. Trying again."
            rm -f interp.grb2
            "$WEIGHTED_COPYGB_ROOT/bin/copygb2" $opts -w "$weight" -xg "$target_grid" gfs.grb2 interp.grb2
        fi
    fi
    test -s interp.grb2
    cp -fp interp.grb2 "$outfile"
}

interp_gfs() {
    interp_record "$1" "$2" gfs
}

interp_both() {
    interp_record "$1" "$2" both
}

run_cmdfile() {
    rm -rf "$workdir"/by-record
    rm -rf "$workdir"/by-field

    mkdir "$workdir"/by-record
    mkdir "$workdir"/by-field

    export SCR_CMDFILE=cmdfile
    export SCR_IMMEDIATE_EXIT=no
    export SCR_PGMMODEL=MPMD
    export SCR_VERBOSITY=quiet
    srun -l "$mpiserial"
}

combine_files() {
    if [[ "$chosen_input" =~ hfs && -s "$outdir"/"$chosen_input" ]] ; then
        local have_hafs=YES
    else
        local have_hafs=NO
    fi

    rm -rf "$outdir/merged-by-field"
    mkdir "$outdir/merged-by-field"

    local startdir="$PWD"
    cd "$workdir/by-field"

    rm -f listing
    ls -1 | grep -E 'grb2$' | sort -t _ -k1,1 > listing

    local fields=$( cat "$homedir/scripts/cmdfile.sh" | grep ' mb"' | sed 's,^[^"]*",,g' | sed 's, .*,,g' | sort -u | grep -v GRD )

    for field in $fields UVGRD SFC ; do
        cat $( grep GFS listing | grep "$field" ) > "$outdir/merged-by-field/${gfs_prefix}.$field.grb2"
        if [[ "$have_hafs" == YES ]] ; then
            cat $( grep GFS_ALONE_ listing | grep "$field" ) \
                $( grep MERGED listing | grep "$field" ) \
                > "$outdir/merged-by-field/${chosen_prefix}.$field.grb2"
        fi
    done

    cd "$startdir"
}

wgrib2_to_netcdf() {
    rm -rf "$outdir/as-netcdf"
    mkdir "$outdir/as-netcdf"

    rm -f cmdfile

    for grb2 in "$outdir/merged-by-field"/*grb2 ; do
        nc="$outdir/as-netcdf"/$( basename "$grb2" | sed 's,grb2$,nc,g' )
        echo wgrib2 "$grb2" -nc4 -netcdf "$nc"
    done > cmdfile

    export SCR_CMDFILE=cmdfile
    export SCR_IMMEDIATE_EXIT=no
    export SCR_PGMMODEL=MPMD
    srun -l "$mpiserial"
}
