## GFS + HAFS GRIB Merger

Merges HAFS and GFS data in real-time; used by the MPAS HFIP 2025 experiment. There were two configurations: GFS-only and HAFS+GFS. Initially, the GFS-only wasn't planned. However, many technical challenges forced us to have that backup configuration working first.

The target grid is a global latitude-longitude grid at 1/8 degree resolution. That's huge, so we had to split output into multiple files to work around WPS Ungrib's limitations.

This workflow:

1. Downloads HAFS and GFS data for the current cycle.
2. Downloads the storm message files.
3. Chooses a "storm of interest" based on some heuristics.
4. Interpolates GFS data to a high-resolution grid.
5. Imports GFS data and HAFS data to a high-resolution grid. This is a weighted merge with HAFS having more of an effect in the troposphere.
6. Deliver to an output directory for mpas_app to use.

Note that this provides two sets of GRIB files. One is for GFS only, and the other is HAFS+GFS. This way, if HAFS ran no  storms in the basin of interest, the model can still proceed.

The GRIB files are split into one per variable due to WPS Ungrib's 2 GB limitation. (32-bit signed integer indexing.) To use this, the mpas_app's ungrib.py needs to be modified to take multiple files.

### Output Directory

- `chosen_storm.txt` - contains something like "13l.2025102900.hfsa.VARNAME.grb2". See next section.
- `chosen_storm_reasoning.txt` - explains why the storm was chosen
- `merged_by_field/` - directory with the output GRIB files
- `message1` through `message7` - downloaded storm message files
- `gfs*.grb*` - downloaded GFS GRIB files
- `*.parent.*grb2*` - downloaded HAFS parent domain GRIB files
- `as-netcdf` - NetCDF conversions of the GRIB files, for diagnostic purposes only
- `ready` - created when processing is complete; indicates the data is ready for use

### Output GRIB Files

Found within the merged_by_field/ subdirectory, you'll see something like this:

- `00x.2025102900.gfso.CLMR.grb2`
- `00x.2025102900.gfso.DZDT.grb2`
- `00x.2025102900.gfso.GRLE.grb2`
- `00x.2025102900.gfso.HGT.grb2`
- `00x.2025102900.gfso.ICMR.grb2`
- `00x.2025102900.gfso.RWMR.grb2`
- `00x.2025102900.gfso.SFC.grb2`
- `00x.2025102900.gfso.SNMR.grb2`
- `00x.2025102900.gfso.SPFH.grb2`
- `00x.2025102900.gfso.TMP.grb2`
- `00x.2025102900.gfso.UVGRD.grb2`
- `00x.2025102900.gfso.VVEL.grb2`
- `13l.2025102900.hfsa.CLMR.grb2`
- `13l.2025102900.hfsa.DZDT.grb2`
- `13l.2025102900.hfsa.GRLE.grb2`
- `13l.2025102900.hfsa.HGT.grb2`
- `13l.2025102900.hfsa.ICMR.grb2`
- `13l.2025102900.hfsa.RWMR.grb2`
- `13l.2025102900.hfsa.SFC.grb2`
- `13l.2025102900.hfsa.SNMR.grb2`
- `13l.2025102900.hfsa.SPFH.grb2`
- `13l.2025102900.hfsa.TMP.grb2`
- `13l.2025102900.hfsa.UVGRD.grb2`
- `13l.2025102900.hfsa.VVEL.grb2`

The "00x" files are GFS-only GRIB files. Others have the HAFS data for the specified storm.
For reasons of file size, variables are split between files.
Horizontal wind is in UVGRD, 2D fields are in SFC, and all others have their own file.

In chosen_storm.txt, you'll see this:

- `13l.2025102900.hfsa.VARNAME.grb2`

Speaking in shell globs, that should've been `13l.2025102900.hfsa.*.grb2`.
That would be unwise output since putting shell metacharacters into your strings can cause problems.
Hence, we assume the downstream workflows are smart enough to know what to do with `VARNAME`.