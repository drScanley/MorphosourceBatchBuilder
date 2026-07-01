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
remotes::install_github("drScanley/MorphosourceBatchBuilder/")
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
`DIRECTORY`). On
