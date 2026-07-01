# MorphosourceBatchBuilder <img src="man/figures/logo.png" align="right" height="139" alt="" />

An R package for generating formatted [MorphoSource](https://www.morphosource.org)
batch upload manifests from CT scanner metadata files. Specimen data is
retrieved automatically from [GBIF](https://www.gbif.org), and anatomical
part strings are optionally annotated with [Uberon](https://uberon.github.io)
ontology terms.

---

## Contents

- [Installation](#installation)
- [Overview](#overview)
- [Supported scanners](#supported-scanners)
- [Quick start](#quick-start)
- [Parameters](#parameters)
- [File naming conventions](#file-naming-conventions)
- [Delimiter options](#delimiter-options)
- [Uberon ontology matching](#uberon-ontology-matching)
- [GBIF specimen lookup](#gbif-specimen-lookup)
- [Output files](#output-files)
- [Caveats and limitations](#caveats-and-limitations)
- [After the run](#after-the-run)
- [Dependencies](#dependencies)
- [Citation](#citation)
- [License](#license)

---

## Installation

```r
# Install from GitHub
remotes::install_github("drScanley/MorphosourceBatchBuilder")
```

To build and install locally from source:

```r
# Generate documentation then install
roxygen2::roxygenise()
devtools::install()
```

---

## Overview

`MorphosourceBatchBuilder` automates the most time-consuming parts of
preparing a MorphoSource batch upload:

1. **Parses CT scanner metadata files** to extract scan parameters
   (voxel size, voltage, current, filter, exposure, detector geometry, etc.)
   for Phoenix `.pca`, Nikon `.xtekct`, and Bruker `.log` formats.
2. **Queries GBIF** for each specimen using its Darwin Core triplet
   (institution code, collection code, catalog number) to populate
   taxonomic, geographic, and collector fields automatically.
3. **Optionally queries the Uberon ontology** via the EMBL-EBI OLS4 API
   to assign standardised anatomical GUIDs and labels to specimen part
   strings parsed from filenames.
4. **Writes a formatted `.xlsx` manifest** ready for direct submission
   to MorphoSource, along with CSV reports of any specimens or part
   strings that could not be matched automatically.

---

## Supported scanners

| Scanner brand | Metadata file type | Key fields extracted |
|---------------|--------------------|----------------------|
| Phoenix       | `.pca`             | Voxel size, projections, voltage, current, filter, frame averaging, exposure, FDD, FOD, detector pixels and pixel size |
| Nikon         | `.xtekct`          | Voxel size, projections, voltage, current, filter, FDD, FOD, detector pixels and pixel size |
| Bruker        | `.log`             | Voxel size, projections, voltage, current, filter, frame averaging, exposure, FDD, FOD, detector pixels and pixel size |

Support for additional scanner formats can be added via the internal
scanner dispatch table — see [Adding a new scanner](#adding-a-new-scanner).

---

## Quick start

Copy all metadata files for a **single collection** into a dedicated
folder, then run:

```r
library(MorphosourceBatchBuilder)

# Minimal call — UF Herpetology Phoenix run with all defaults
MSMetadataBatch("UFHERP")
```

For a more customised run:

```r
# CAS Ichthyology, Nikon scanner, two-part file naming,
# restricted access, no Uberon annotation, no GBIF ID column
MSMetadataBatch(
  DIRECTORY        = "CAS-ichthyology/",
  Institution      = "CAS",
  CollectionCode   = "Fish",
  Creator          = "Jaimi Gray",
  Scanning.system  = "Nikon",
  Name.system      = "2Part",
  media_pub_status = "restricted download",
  include_uberon   = FALSE,
  include_gbif_id  = FALSE
)
```

---

## Parameters

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `DIRECTORY` | `character` | — | Path to folder containing metadata files. All metadata files and output will be read from and written to this folder. |
| `Institution` | `character` | `"UF"` | Darwin Core institution code (e.g. `"UF"`, `"CAS"`, `"MCZ"`). Used for both GBIF lookup and output manifest. |
| `CollectionCode` | `character` | `"herp"` | Darwin Core collection code (e.g. `"herp"`, `"fish"`). Used for both GBIF lookup and output manifest. |
| `Creator` | `character` | `"Edward Stanley"` | Name(s) of the individual(s) who produced the CT data. Appears in `media.creator`, `imaging_event.creator`, and `processing_event.creator` columns. |
| `Scanning.system` | `character` | `"Phoenix"` | CT scanner brand. Must be one of `"Phoenix"`, `"Nikon"`, or `"Bruker"`. |
| `Delimiter` | `character` | `"D1"` | Rule for splitting filename tokens. See [Delimiter options](#delimiter-options). |
| `Name.system` | `character` | `"3Part"` | Filename naming convention. See [File naming conventions](#file-naming-conventions). |
| `AddAccessionFirst` | `character` | `""` | Optional string prepended to the parsed catalog number (e.g. `"R"` turns `12345` into `R12345`). |
| `AddAccessionLast` | `character` | `""` | Optional string appended to the parsed catalog number (e.g. `"-frog"` turns `12345` into `12345-frog`). |
| `media_pub_status` | `character` | `"private"` | MorphoSource publication status. One of `"private"`, `"restricted download"`, or `"open download"`. |
| `media_type` | `character` | `"CTImageSeries"` | MorphoSource media type field. |
| `media_raw_or_derived` | `character` | `"derived"` | Whether files contain raw radiographs (`"raw"`) or derived data such as tomograms or meshes (`"derived"`). |
| `exposure` | `character` | `"Unreported"` | Exposure time value. Used by the Nikon parser only, when exposure is not present in the `.xtekct` file. |
| `similarity_threshold` | `numeric` | `0.8` | Minimum string similarity score (0–1) for an automatic Uberon match. Terms scoring below this threshold trigger an interactive disambiguation prompt. Only used when `include_uberon = TRUE`. |
| `include_uberon` | `logical` | `TRUE` | If `TRUE`, queries the Uberon OLS4 API to annotate anatomical part strings and adds `media.part_uberon_guid` and `media.part_uberon_term` columns to output. If `FALSE`, the API is not called and these columns are omitted. |
| `include_gbif_id` | `logical` | `TRUE` | If `TRUE`, includes the `biological_specimen.gbif_id` column in output. If `FALSE`, the column is dropped from the final `.xlsx` file. The GBIF ID is still used internally for summary reporting either way. |

---

## File naming conventions

The function parses catalog numbers and specimen part strings directly
from metadata filenames. Two conventions are supported:

### Three-part naming — `Name.system = "3Part"`

Files are named `INST-COLL-CATNO` or `INST-COLL-CATNO-PART`.

| Filename token | Content |
|----------------|---------|
| 1st | Institution code (e.g. `UF`) |
| 2nd | Collection code (e.g. `herp`) |
| 3rd | Catalog number (e.g. `12345`) |
| 4th (optional) | Specimen part (e.g. `skull`) |

Example: `UF-herp-12345-skull.pca`

### Two-part naming — `Name.system = "2Part"`

Files are named `INST-CATNO` or `INST-CATNO-PART`.

| Filename token | Content |
|----------------|---------|
| 1st | Institution code (e.g. `UF`) |
| 2nd | Catalog number (e.g. `12345`) |
| 3rd (optional) | Specimen part (e.g. `skull`) |

Example: `UF-12345-skull.pca`

If no part token is present, `media.part` defaults to
`"entire specimen"`.

### Accession qualifiers

Some collections use catalog numbers with leading or trailing
non-numeric qualifiers:

```r
# MCZ Herpetology specimen R12345
MSMetadataBatch("MCZHERP", Institution = "MCZ",
                CollectionCode = "herp", AddAccessionFirst = "R")

# Collection with trailing qualifier
MSMetadataBatch("MYDIR", AddAccessionLast = "-frog")
```

---

## Delimiter options

Filename tokens are split using one of four pre-set delimiter rules,
or a custom regex pattern:

| Code | Splits on | Example filename |
|------|-----------|-----------------|
| `"D1"` | Spaces, hyphens, underscores | `UF-herp-12345.pca` |
| `"D2"` | Spaces, underscores | `UF_herp_12345.pca` |
| `"D3"` | Hyphens, underscores | `UF-herp-12345.pca` |
| `"D4"` | Spaces, hyphens | `UF herp 12345.pca` |
| Custom | Any valid R regex | Pass the regex string directly |

---

## Uberon ontology matching

When `include_uberon = TRUE` (the default), the function queries the
[EMBL-EBI OLS4 API](https://www.ebi.ac.uk/ols4) to match each unique
anatomical part string from filenames against the
[Uberon multi-species anatomy ontology](https://uberon.github.io).

### Automatic matching

If the top candidate scores at or above `similarity_threshold` and
is clearly better than the second candidate (score gap ≥ 0.1), it
is accepted automatically and written to the output without prompting.

### Disambiguation prompts

If a term is ambiguous — either because the top score is below
`similarity_threshold` or because the top two candidates are very
close in score — the function pauses and presents a numbered table
of up to 10 candidates:

```
  Ambiguous Uberon match for 'dentary':
  No.  Label                          GUID                 Score
  --------------------------------------------------------------
  1    dentary                        UBERON:0004742       0.857
  2    dentary bone                   UBERON:0001684       0.720
  3    lower jaw region               UBERON:0001710       0.455
  ...
  --------------------------------------------------------------
  Enter a number between 1 and 10 to select a match,
  or press [Enter] to keep raw string:
```

Enter the row number to accept a match, or press Enter to keep the
raw string unchanged.

### Caching

Confirmed matches — including user decisions to keep raw strings —
are cached both in memory and on disk (`uberon_cache.rds` in
`DIRECTORY`). On subsequent runs the cache is loaded automatically,
so each unique part string is only ever queried once.

### Non-interactive sessions

In non-interactive sessions (e.g. scheduled jobs, RMarkdown
rendering), disambiguation prompts are skipped and the raw string
is kept with a warning. Set `include_uberon = FALSE` to suppress
all Uberon activity in automated contexts.

### Output columns

| Column | Example value |
|--------|---------------|
| `media.part` | `dentary` (raw string, always present) |
| `media.part_uberon_guid` | `UBERON:0004742` |
| `media.part_uberon_term` | `UBERON:0004742 \| dentary` |

---

## GBIF specimen lookup

For each file the function queries the
[GBIF Occurrence API](https://www.gbif.org/developer/occurrence) via
[`rgbif`](https://docs.ropensci.org/rgbif/) using the Darwin Core
triplet (`catalogNumber`, `institutionCode`, `collectionCode`).

### Fields retrieved

| Output column | GBIF field |
|---------------|------------|
| `biological_specimen.gbif_id` | `key` (GBIF internal ID) |
| `biological_specimen.occurrence_id` | `occurrenceID` |
| `taxonomy.taxonomy_genus` | `genus` |
| `taxonomy.taxonomy_species` | `species` |
| `biological_specimen.date_created` | `eventDate` |
| `biological_specimen.creator` | `recordedBy` |
| `biological_specimen.latitude` | `decimalLatitude` |
| `biological_specimen.longitude` | `decimalLongitude` |

### Warning conditions

The function issues specific warnings for each of the following
situations, and continues processing remaining files rather than
halting:

| Condition | Warning message |
|-----------|-----------------|
| API unreachable | `"GBIF API call failed for..."` |
| No record found | `"No GBIF record found for..."` |
| Multiple records returned | `"Multiple GBIF records (n) found... using first match"` |
| Institution code mismatch | `"GBIF record institution code '...' does not match requested '...'"` |
| Collection code mismatch | `"GBIF record collection code '...' does not match requested '...'"` |
| Catalog number mismatch | `"GBIF record catalog number '...' does not match requested '...'"` |
| No coordinates on record | `"GBIF record for ... has no coordinate data"` |

---

## Output files

All files are written to `DIRECTORY`.

| File | Contents | Always written |
|------|----------|----------------|
| `<dir> morphosource batch.xlsx` | Formatted MorphoSource batch manifest | Yes |
| `<dir> missing gbif records.csv` | Specimens with no GBIF match | Only if missing records exist |
| `<dir> unmatched uberon parts.csv` | Part strings with no Uberon match | Only if `include_uberon = TRUE` and unmatched parts exist |
| `uberon_cache.rds` | Persistent Uberon lookup cache | Only if `include_uberon = TRUE` |

### Console summary

At the end of each run a summary is printed to the console:

```
── GBIF Summary ─────────────────────────────────────────────
  2 of 45 specimen(s) had no GBIF record:

  File                                     Inst     Collection   Catalog No.
  ------------------------------------------------------------------------
  UF-herp-99999.pca                        UF       herp         99999
  UF-herp-88888.pca                        UF       herp         88888
  ------------------------------------------------------------------------
  These rows have been left blank — fill in specimen data manually.

── Uberon Summary ───────────────────────────────────────────
  Matched:   43 part(s)
  Unmatched: 2 part(s)
```

---

## Caveats and limitations

1. **One collection per run.** Metadata files from different
   institutions or collections must be sorted into separate folders
   before running, as the function applies a single `Institution` and
   `CollectionCode` to all files in `DIRECTORY`.

2. **One naming convention per run.** Two-part and three-part named
   files cannot be mixed in the same run. Keep them in separate
   folders.

3. **Zip file naming.** The zip file for each scan must have the same
   base name as its metadata file (e.g. `UF-herp-12345.pca` →
   `UF-herp-12345.zip`). The function substitutes the extension
   automatically; the zip files do not need to be present in
   `DIRECTORY`.

4. **Media part parsing.** The fourth filename token (three-part
   naming) or third token (two-part naming) is used as `media.part`.
   Collections with complex multi-part specimen numbers may require
   custom delimiter settings or post-processing.

5. **Uberon prompts in non-interactive sessions.** Disambiguation
   prompts are skipped silently when running non-interactively. Use
   `include_uberon = FALSE` to disable Uberon lookups entirely in
   automated pipelines.

6. **GBIF coverage.** Not all museum specimens are indexed in GBIF.
   Newly accessioned specimens or collections not yet published to
   GBIF will produce missing-record warnings. Affected rows are
   written to `missing gbif records.csv` for manual completion.

---

## Adding a new scanner

New scanner formats can be added by:

1. Writing a `parse_<scanner>()` helper function following the same
   pattern as `parse_phoenix()`, `parse_nikon()`, and
   `parse_bruker()`, returning a named list with the fields:
   `Voxelsize`, `ImageNo`, `Voltage`, `Current`, `Filter`, `Avg`,
   `TimingVal`, `FDD`, `FOD`, `PixelsizeX`, `NrPixelsX`,
   `PixelsizeY`, `NrPixelsY`, `Wattage`.

2. Adding an entry to the `scanner_config` dispatch table inside
   `MSMetadataBatch()`:

```r
scanner_config <- list(
  Phoenix  = list(ext = ".pca",       parser = function(p) parse_phoenix(p)),
  Nikon    = list(ext = ".xtekct",    parser = function(p) parse_nikon(p, exposure)),
  Bruker   = list(ext = ".log",       parser = function(p) parse_bruker(p)),
  MyScanner = list(ext = ".myext",    parser = function(p) parse_myscanner(p))  # new
)
```

---

## After the run

1. Open the output `.xlsx` file and copy the cells directly into the
   MorphoSource batch manifest template.
2. Fill in any rows flagged in `missing gbif records.csv` manually.
3. Review any unmatched Uberon terms in
   `unmatched uberon parts.csv` and correct them if needed.
4. Upload zip files to the Duke server separately — they are not
   moved or modified by this function.
5. Funding, scanner details, and scanning institution are entered on
   the MorphoSource upload page rather than in the manifest —
   include those details in your email to MorphoSource.

---

## Dependencies

| Package | Role |
|---------|------|
| [`rgbif`](https://docs.ropensci.org/rgbif/) | GBIF occurrence API queries |
| [`stringr`](https://stringr.tidyverse.org) | String formatting |
| [`readr`](https://readr.tidyverse.org) | Numeric parsing from metadata files |
| [`openxlsx`](https://ycphs.github.io/openxlsx/) | Excel output (no Java dependency) |
| [`jsonlite`](https://jeroen.r-universe.dev/jsonlite) | Uberon OLS4 API response parsing |

All dependencies are declared under `Imports` in `DESCRIPTION` and
are installed automatically with the package.

---

## Citation

If you use `MorphosourceBatchBuilder` in your work please cite:

```
Stanley, E.L. (2024). MorphosourceBatchBuilder: Generate MorphoSource
Batch Upload Manifests from CT Scanner Metadata. R package version 0.1.0.
https://github.com/drScanley/MorphosourceBatchBuilder
```

---

## License

GPL (>= 3) — see [LICENSE](LICENSE) for details.
