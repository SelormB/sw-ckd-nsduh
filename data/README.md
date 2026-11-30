# Data

The analysis uses the **NSDUH 2021–2023 public-use file** (tab-delimited, about 1.2 GB unzipped; file name `NSDUH_2021_2023_Tab.txt`). It is not stored here: it is too large for GitHub, and SAMHSA distributes it under its own terms.

`code/kd_nsduh.R` downloads it automatically on first run, from
`https://www.samhsa.gov/data/system/files/media-puf-file/nsduh-2021-2023-ds0001-bndl-data-tsv_v1.zip`,
into its output folder (`KD_OUT`). If that link moves, download the 2021–2023 public-use file from SAMHSA's data archive and place the zip there.

Variables used: listed in `results/real_data/main/table0_variables.csv`. Outcome: `IRSUITRYYR`. Design: weight `ANALWT2_C1`, strata `VESTR_C`, PSU `VEREP`.

You must follow SAMHSA's data use terms, including never attempting to identify any respondent.
