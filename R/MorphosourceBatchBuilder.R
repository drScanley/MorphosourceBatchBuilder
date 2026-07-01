#' Extract CT metadata and specimen information to create a MorphoSource Batch manifest
#'
#' @param DIRECTORY Path to the directory with your files.
#' @param Institution Darwin Core code of the institution where your specimens
#'   are from (e.g. `"UF"`, `"CAS"`, `"MCZ"`).
#' @param CollectionCode Darwin Core code of the collection where your specimens
#'   are from (e.g. `"herp"`, `"fish"`).
#' @param Creator Individual or individuals that produced the original data.
#' @param Scanning.system Brand of CT scanner: `"Bruker"`, `"Nikon"`, or
#'   `"Phoenix"`.
#' @param Delimiter Characters used to split Darwin Core triplets:
#'   `"D1"` = spaces, hyphens, underscores; `"D2"` = spaces, underscores;
#'   `"D3"` = underscores, hyphens; `"D4"` = spaces, hyphens.
#' @param Name.system How to parse file names: `"3Part"` (Inst:Col:SpecNo
#'   e.g. UF-Herp-123) or `"2Part"` (Inst:SpecNo e.g. UF-123).
#' @param AddAccessionFirst Optional leading qualifier added to specimen number
#'   (e.g. `"R"` -> R12345).
#' @param AddAccessionLast Optional trailing qualifier added to specimen number
#'   (e.g. `"-frog"` -> 12345-frog).
#' @param media_pub_status Publication status: `"private"`,
#'   `"restricted download"`, or `"open download"`.
#' @param media_type Pre-set type of data.
#' @param media_raw_or_derived Whether the media contains `"raw"` (radiographs)
#'   or `"derived"` (tomograms, meshes, etc.) data.
#' @param exposure Exposure time value used by the Nikon parser when not present
#'   in the metadata file; defaults to `"Unreported"`.
#' @param similarity_threshold Numeric 0-1; minimum similarity score for an
#'   automatic Uberon ontology match. Terms below this threshold trigger an
#'   interactive disambiguation prompt. Default is `0.8`.
#' @param include_uberon Logical; if `TRUE` (default) the output will include
#'   `media.part_uberon_guid` and `media.part_uberon_term` columns and the
#'   Uberon API will be queried. If `FALSE` the API is not called, no
#'   disambiguation prompts are shown, and the columns are omitted from output.
#' @param include_gbif_id Logical; if `TRUE` (default) the output will include
#'   the `biological_specimen.gbif_id` column. If `FALSE` the column is omitted
#'   from the final xlsx output. The GBIF ID is still used internally for
#'   summary reporting regardless of this setting.
#'
#' @return A formatted `.xlsx` file written to `DIRECTORY` for MorphoSource
#'   batch upload. Also writes a CSV of any specimens not found in GBIF and,
#'   if `include_uberon = TRUE`, a CSV of any anatomical part strings not
#'   matched in Uberon. Returns the output `data.frame` invisibly.
#'
#' @examples
#' \dontrun{
#' # Default UF Herpetology run
#' MSMetadataBatch("UFHERP")
#'
#' # CAS Ichthyology run with two-part naming, no Uberon annotation,
#' # no GBIF ID column
#' MSMetadataBatch("CAS-ichthyology/",
#'                 media_pub_status = "restricted download",
#'                 Institution      = "CAS",
#'                 CollectionCode   = "Fish",
#'                 Creator          = "Jaimi Gray",
#'                 Name.system      = "2Part",
#'                 include_uberon   = FALSE,
#'                 include_gbif_id  = FALSE)
#' }
#'
#' @export
MSMetadataBatch <- function(
    DIRECTORY,
    Institution          = "UF",            # Darwin Core institution code
    CollectionCode       = "herp",          # Darwin Core collection code
    Creator              = "Edward Stanley",# Data creator name(s)
    Scanning.system      = "Phoenix",       # Scanner brand: "Phoenix", "Nikon", or "Bruker"
    Delimiter            = "D1",            # Filename delimiter rule: "D1","D2","D3","D4"
    Name.system          = "3Part",         # Filename convention: "3Part" or "2Part"
    AddAccessionFirst    = "",              # Optional leading qualifier for specimen number
    AddAccessionLast     = "",              # Optional trailing qualifier for specimen number
    media_pub_status     = "private",       # "private", "restricted download", "open download"
    media_type           = "CTImageSeries", # Pre-set media type
    media_raw_or_derived = "derived",       # "raw" or "derived"
    exposure             = "Unreported",    # Exposure time for Nikon files
    similarity_threshold = 0.8,             # Uberon match confidence threshold (0-1)
    include_uberon       = FALSE,            # Include Uberon ontology columns in output
    include_gbif_id      = FALSE             # Include biological_specimen.gbif_id in output
) {

  # ── Delimiter regex ───────────────────────────────────────────────────────────
  Delimiter1 <- switch(Delimiter,
                       D1 = "[\\ |,_-]+",
                       D2 = "[\\ |,_]+",
                       D3 = "[,_-]+",
                       D4 = "[\\ |,-]+",
                       Delimiter
  )

  # ── Fixed metadata defaults ───────────────────────────────────────────────────
  defaults <- list(
    media_type                               = "CTImageSeries",
    media_raw_or_derived                     = "derived",
    media.series_type                        = "reconstructed image stack",
    media.unit                               = "mm",
    media.part                               = "entire specimen",
    media.preview_file                       = "",
    media.parent_file                        = "",
    media.parent_ms_id                       = "",
    biological_specimen.ms_id                = "",
    biological_specimen.occurrence_id        = "",
    media.short_description                  = "microCT volume and derivatives",
    media.side                               = "NotApplicable",
    media.description                        = "",
    media.orientation                        = "",
    media.identifier                         = "",
    media.keyword                            = "",
    media.date_created                       = "",
    media.related_url                        = "",
    media.map_type                           = "",
    biological_specimen.vouchered            = "yes",
    biological_specimen.identifier           = "",
    biological_specimen.related_url          = "",
    biological_specimen.description          = "",
    biological_specimen.numeric_time         = "",
    biological_specimen.original_location    = "",
    biological_specimen.periodic_time        = "",
    biological_specimen.is_type_specimen     = "",
    biological_specimen.sex                  = "",
    taxonomy.taxonomy_subspecies             = "",
    imaging_event.description                = "",
    imaging_event.software                   = "",
    imaging_event.date_created               = "",
    imaging_event.ct.flux_normalization      = "no",
    imaging_event.ct.geometric_calibration   = "",
    imaging_event.ct.shading_correction      = "no",
    imaging_event.ct.surrounding_material    = "air",
    imaging_event.ct.xray_tube_type          = "",
    imaging_event.ct.target_type             = "reflection",
    imaging_event.ct.detector_type           = "Scintillator (Phosphor used)",
    imaging_event.ct.detector_configuration  = "Area (single or tiled detector)",
    imaging_event.ct.target_material         = "tungsten",
    imaging_event.ct.rotation_number         = "",
    imaging_event.ct.phase_contrast          = "no",
    imaging_event.ct.optical_magnification   = "no",
    imaging_event.ct.acquisition_type        = "",
    imaging_event.photogrammetry.focal_length_type  = "",
    imaging_event.photogrammetry.background_removal = "",
    imaging_event.photography.lens_make      = "",
    imaging_event.photography.lens_model     = "",
    imaging_event.photography.light_source   = "",
    processing_event.date_created            = "",
    processing_event.software                = "DatosX|R",
    processing_event.description             = ""
  )
  list2env(defaults, envir = environment())

  # ── Helper: parse accession number and media part from filename tokens ────────
  parse_accession <- function(parts, name_system, add_first, add_last) {
    idx      <- if (name_system == "3Part") 3L else 2L
    part_idx <- idx + 1L
    acc <- gsub("[^0-9.-]", "", parts[[idx]])
    if (nchar(add_first) >= 1) acc <- paste0(add_first, acc)
    if (nchar(add_last)  >= 1) acc <- paste0(acc, add_last)
    raw_part <- if (length(parts) > idx) parts[[part_idx]] else "entire specimen"
    list(AccessionNo = acc, media.part = raw_part)
  }

  # ── Helper: query GBIF via rgbif ──────────────────────────────────────────────
  query_gbif <- function(accession, institution, collection) {

    res <- tryCatch(
      rgbif::occ_search(
        catalogNumber   = accession,
        institutionCode = institution,
        collectionCode  = collection,
        hasCoordinate   = FALSE,
        limit           = 11
      ),
      error = function(e) {
        warning("GBIF API call failed for ", accession, ": ",
                conditionMessage(e), call. = FALSE)
        return(NULL)
      }
    )

    # Handle API failure
    if (is.null(res) || is.null(res$data)) {
      warning("GBIF API call returned no response for ", accession,
              " \u2014 fill in specimen data manually.", call. = FALSE)
      found <- FALSE

      # Handle no records returned
    } else if (nrow(res$data) == 0) {
      warning("No GBIF record found for ", institution, ":", collection, ":",
              accession, " \u2014 fill in specimen data manually.",
              call. = FALSE)
      found <- FALSE

    } else {

      found <- TRUE
      hits  <- res$data

      # ── Unexpected result checks ──────────────────────────────────────────────

      # Warn if multiple records returned
      if (nrow(hits) > 1) {
        warning("Multiple GBIF records (", nrow(hits), ") found for ",
                institution, ":", collection, ":", accession,
                " \u2014 using first match.", call. = FALSE)
      }

      # Warn if returned institutionCode doesn't match query
      if (!is.null(hits$institutionCode[1]) &&
          !is.na(hits$institutionCode[1]) &&
          tolower(hits$institutionCode[1]) != tolower(institution)) {
        warning("GBIF record institution code '", hits$institutionCode[1],
                "' does not match requested '", institution,
                "' for catalog number: ", accession, call. = FALSE)
      }

      # Warn if returned collectionCode doesn't match query
      if (!is.null(hits$collectionCode[1]) &&
          !is.na(hits$collectionCode[1]) &&
          tolower(hits$collectionCode[1]) != tolower(collection)) {
        warning("GBIF record collection code '", hits$collectionCode[1],
                "' does not match requested '", collection,
                "' for catalog number: ", accession, call. = FALSE)
      }

      # Warn if returned catalogNumber doesn't match query
      if (!is.null(hits$catalogNumber[1]) &&
          !is.na(hits$catalogNumber[1]) &&
          tolower(hits$catalogNumber[1]) != tolower(accession)) {
        warning("GBIF record catalog number '", hits$catalogNumber[1],
                "' does not match requested '", accession,
                "' \u2014 verify this is the correct record.", call. = FALSE)
      }

      # Warn if record has no associated coordinates
      if (is.null(hits$decimalLatitude[1]) ||
          is.na(hits$decimalLatitude[1])) {
        warning("GBIF record for ", accession,
                " has no coordinate data.", call. = FALSE)
      }
    }

    if (found) {
      hits <- res$data
      list(
        gbifID         = as.character(hits$key[1]),
        occurrenceID   = if (!is.null(hits$occurrenceID[1]))
          hits$occurrenceID[1] else "",
        ScientificName = if (!is.null(hits$scientificName[1]))
          hits$scientificName[1] else "",
        Genus          = if (!is.null(hits$genus[1]))
          stringr::str_to_title(hits$genus[1]) else "",
        SpeciesName    = if (!is.null(hits$species[1]))
          gsub(hits$genus[1], "",
               as.character(hits$species[1])) else "",
        DateCollected  = if (!is.null(hits$eventDate[1]))
          hits$eventDate[1] else "",
        Collector      = if (!is.null(hits$recordedBy[1]))
          hits$recordedBy[1] else "",
        Lattitude      = if (!is.null(hits$decimalLatitude[1]))
          hits$decimalLatitude[1] else "",
        Longitude      = if (!is.null(hits$decimalLongitude[1]))
          hits$decimalLongitude[1] else ""
      )
    } else {
      list(gbifID = "", occurrenceID = "", ScientificName = "",
           Genus = "", SpeciesName = "", DateCollected = "",
           Collector = "", Lattitude = "", Longitude = "")
    }
  }

  # ── Helper: query Uberon OLS4 API for a part term ─────────────────────────────
  lookup_uberon <- function(term, cache, threshold = similarity_threshold) {

    if (exists(term, envir = cache, inherits = FALSE)) {
      return(get(term, envir = cache, inherits = FALSE))
    }

    if (tolower(trimws(term)) %in% c("entire specimen", "", "na")) {
      result <- list(guid = "", label = "", combined = "", matched = FALSE)
      assign(term, result, envir = cache)
      return(result)
    }

    res <- tryCatch({
      url <- utils::URLencode(
        paste0("https://www.ebi.ac.uk/ols4/api/search?q=", term,
               "&ontology=uberon&rows=10&exact=false")
      )
      response <- jsonlite::fromJSON(url, flatten = TRUE)
      hits     <- response$response$docs

      if (!is.null(hits) && nrow(hits) > 0) {

        scores <- vapply(hits$label, function(lbl) {
          utils::adist(tolower(term), tolower(lbl)) /
            max(nchar(term), nchar(lbl))
        }, numeric(1))
        similarities <- 1 - scores

        top_match  <- hits[1, ]
        top_sim    <- similarities[1]
        second_sim <- if (nrow(hits) > 1) similarities[2] else 0

        is_ambiguous <- top_sim < threshold ||
          (nrow(hits) > 1 && (top_sim - second_sim) < 0.1)

        if (is_ambiguous) {
          message("\n  Ambiguous Uberon match for '", term, "':")
          message(sprintf("  %-4s %-30s %-20s %-6s",
                          "No.", "Label", "GUID", "Score"))
          message("  ", strrep("-", 62))
          for (j in seq_len(nrow(hits))) {
            message(sprintf("  %-4s %-30s %-20s %-6s",
                            j,
                            hits$label[j],
                            hits$obo_id[j],
                            round(similarities[j], 3)))
          }
          message("  ", strrep("-", 62))
          message("  Enter a number between 1 and ", nrow(hits),
                  " to select a match, or press [Enter] to keep raw string: ")

          user_input <- if (interactive()) {
            trimws(readline())
          } else {
            warning("Non-interactive session: cannot prompt for '", term,
                    "' \u2014 raw string kept.", call. = FALSE)
            ""
          }

          if (nchar(user_input) == 0) {
            list(guid = "", label = "", combined = "", matched = FALSE)
          } else {
            choice <- suppressWarnings(as.integer(user_input))
            if (is.na(choice) || choice < 1 || choice > nrow(hits)) {
              warning("Invalid selection for '", term,
                      "' \u2014 raw string kept.", call. = FALSE)
              list(guid = "", label = "", combined = "", matched = FALSE)
            } else {
              list(
                guid     = hits$obo_id[choice],
                label    = hits$label[choice],
                combined = paste0(hits$obo_id[choice], " | ",
                                  hits$label[choice]),
                matched  = TRUE
              )
            }
          }

        } else {
          list(
            guid     = top_match$obo_id,
            label    = top_match$label,
            combined = paste0(top_match$obo_id, " | ", top_match$label),
            matched  = TRUE
          )
        }

      } else {
        list(guid = "", label = "", combined = "", matched = FALSE)
      }
    },
    error = function(e) {
      warning("Uberon API call failed for '", term, "': ",
              conditionMessage(e), call. = FALSE)
      list(guid = "", label = "", combined = "", matched = FALSE)
    })

    assign(term, res, envir = cache)
    return(res)
  }

  # ── Helper: clean a value extracted from a metadata file ─────────────────────
  clean_val <- function(linn, pattern, remove_prefix, numeric = TRUE) {
    hit <- linn[grep(pattern, linn)]
    val <- gsub(remove_prefix, "", as.character(hit))
    if (numeric) readr::parse_number(val) else val
  }

  # ── Helper: normalise filter strings ─────────────────────────────────────────
  clean_filter <- function(f) {
    f <- as.character(f)
    if (isTRUE(f %in% c("Unknown", "Please define a filter."))) "None" else f
  }

  # ── Helper: parse Phoenix .pca file ──────────────────────────────────────────
  parse_phoenix <- function(path) {
    linn <- readLines(path)
    kV   <- clean_val(linn, "^Voltage=",    "Voltage=")
    uA   <- clean_val(linn, "^Current=",    "Current=")
    list(
      Voxelsize  = clean_val(linn, "^VoxelSizeX",  "VoxelSizeX="),
      ImageNo    = clean_val(linn, "^NumberImages", "NumberImages=")[1],
      Voltage    = kV,
      Current    = uA,
      Filter     = clean_filter(gsub("Filter=", "",
                                     linn[grep("^Filter=", linn)])),
      Avg        = clean_val(linn, "^Avg=",         "Avg=")[2],
      TimingVal  = clean_val(linn, "^TimingVal=",   "TimingVal="),
      FDD        = clean_val(linn, "^FDD=",         "FDD="),
      FOD        = clean_val(linn, "^FOD=",         "FOD="),
      PixelsizeX = clean_val(linn, "^PixelsizeX=",  "PixelsizeX="),
      NrPixelsX  = clean_val(linn, "^NrPixelsX=",   "NrPixelsX="),
      PixelsizeY = clean_val(linn, "^PixelsizeY=",  "PixelsizeY="),
      NrPixelsY  = clean_val(linn, "^NrPixelsY=",   "NrPixelsY="),
      Wattage    = kV * uA / 1e6
    )
  }

  # ── Helper: parse Nikon .xtekct file ─────────────────────────────────────────
  parse_nikon <- function(path, exposure_override) {
    linn <- readLines(path)
    kV   <- clean_val(linn, "^XraykV=",  "XraykV=")
    uA   <- clean_val(linn, "^XrayuA=",  "XrayuA=")
    list(
      Voxelsize  = clean_val(linn, "^VoxelSizeX=",          "VoxelSizeX="),
      ImageNo    = clean_val(linn, "^Projections",           "Projections="),
      Voltage    = kV,
      Current    = uA,
      Filter     = clean_filter(gsub("Filter_ThicknessMM=", "",
                                     linn[grep("^Filter_ThicknessMM=", linn)])),
      Avg        = "unreported",
      TimingVal  = exposure_override,
      FDD        = clean_val(linn, "^SrcToDetector=",        "SrcToDetector="),
      FOD        = clean_val(linn, "^SrcToObject=",          "SrcToObject="),
      PixelsizeX = clean_val(linn, "^DetectorPixelSizeX=",   "DetectorPixelSizeX="),
      NrPixelsX  = clean_val(linn, "^DetectorPixelsX=",      "DetectorPixelsX="),
      PixelsizeY = clean_val(linn, "^DetectorPixelSizeY=",   "DetectorPixelSizeY="),
      NrPixelsY  = clean_val(linn, "^DetectorPixelsY=",      "DetectorPixelsY="),
      Wattage    = kV * uA / 1e6
    )
  }

  # ── Helper: parse Bruker .log file ───────────────────────────────────────────
  parse_bruker <- function(path) {
    linn <- readLines(path)
    kV   <- clean_val(linn, "^Source Voltage \\(kV\\)", "Source Voltage \\(kV\\)=")
    uA   <- clean_val(linn, "^Source Current",           "Source Current.*=")
    ti   <- clean_val(linn, "^Exposure",                 "Exposure.*=")
    list(
      Voxelsize  = clean_val(linn, "^Pixel Size \\(um\\)", "Pixel Size \\(um\\)="),
      ImageNo    = clean_val(linn, "^Number Of Files",      "Number Of Files="),
      Voltage    = kV,
      Current    = uA,
      Filter     = clean_filter(gsub("Filter=", "",
                                     as.character(linn[grep("^Filter=", linn)][1]))),
      Avg        = clean_val(linn, "^Frame Averaging",      "Frame Averaging.*="),
      TimingVal  = ti / 1000,
      FDD        = clean_val(linn, "^Camera to Source",     "Camera to Source.*="),
      FOD        = clean_val(linn, "^Object to Source",     "Object to Source.*="),
      PixelsizeX = clean_val(linn, "^Camera Pixel Size",    "Camera Pixel Size.*="),
      NrPixelsX  = clean_val(linn, "^Number Of Rows",       "Number Of Rows.*="),
      PixelsizeY = clean_val(linn, "^Camera Pixel Size",    "Camera Pixel Size.*="),
      NrPixelsY  = clean_val(linn, "^Number Of Columns",    "Number Of Columns.*="),
      Wattage    = kV * uA / 1e6
    )
  }

  # ── Helper: build one output row ─────────────────────────────────────────────
  build_row <- function(zip, acc, part, uberon, bio, scan) {

    row <- data.frame(
      col1                                       = "",
      col2                                       = "",
      media.media_file                           = zip,
      media.preview_file                         = media.preview_file,
      media.media_type                           = media_type,
      media.raw_or_derived                       = media_raw_or_derived,
      media.parent_file                          = media.parent_file,
      media.parent_ms_id                         = media.parent_ms_id,
      biological_specimen.ms_id                  = biological_specimen.ms_id,
      biological_specimen.gbif_id                = bio$gbifID,
      biological_specimen.occurrence_id          = bio$occurrenceID,
      biological_specimen.institution_code       = Institution,
      biological_specimen.collection_code        = CollectionCode,
      biological_specimen.catalog_number         = acc,
      media.part                                 = part,
      media.short_description                    = media.short_description,
      media.side                                 = media.side,
      media.description                          = media.description,
      media.creator                              = Creator,
      media.orientation                          = media.orientation,
      media.identifier                           = media.identifier,
      media.keyword                              = media.keyword,
      media.date_created                         = media.date_created,
      media.related_url                          = media.related_url,
      media.x_spacing                            = scan$Voxelsize,
      media.y_spacing                            = scan$Voxelsize,
      media.z_spacing                            = scan$Voxelsize,
      media.slice_thickness                      = scan$Voxelsize,
      media.series_type                          = media.series_type,
      media.unit                                 = media.unit,
      media.map_type                             = media.map_type,
      biological_specimen.identifier             = biological_specimen.identifier,
      biological_specimen.related_url            = biological_specimen.related_url,
      biological_specimen.date_created           = bio$DateCollected,
      biological_specimen.creator                = bio$Collector,
      biological_specimen.description            = biological_specimen.description,
      biological_specimen.latitude               = bio$Lattitude,
      biological_specimen.longitude              = bio$Longitude,
      biological_specimen.numeric_time           = biological_specimen.numeric_time,
      biological_specimen.original_location      = biological_specimen.original_location,
      biological_specimen.periodic_time          = biological_specimen.periodic_time,
      biological_specimen.is_type_specimen       = biological_specimen.is_type_specimen,
      biological_specimen.sex                    = biological_specimen.sex,
      biological_specimen.vouchered              = biological_specimen.vouchered,
      taxonomy.taxonomy_genus                    = bio$Genus,
      taxonomy.taxonomy_species                  = bio$SpeciesName,
      taxonomy.taxonomy_subspecies               = taxonomy.taxonomy_subspecies,
      imaging_event.description                  = imaging_event.description,
      imaging_event.creator                      = Creator,
      imaging_event.software                     = imaging_event.software,
      imaging_event.date_created                 = imaging_event.date_created,
      imaging_event.ct.exposure_time             = scan$TimingVal,
      imaging_event.ct.flux_normalization        = imaging_event.ct.flux_normalization,
      imaging_event.ct.pixel_spacing_calibration = imaging_event.ct.geometric_calibration,
      imaging_event.ct.shading_correction        = imaging_event.ct.shading_correction,
      imaging_event.ct.ie_filter                 = scan$Filter,
      imaging_event.ct.frame_averaging           = scan$Avg,
      imaging_event.ct.projections               = scan$ImageNo,
      imaging_event.ct.voltage                   = scan$Voltage,
      imaging_event.ct.power                     = scan$Wattage,
      imaging_event.ct.amperage                  = scan$Current,
      imaging_event.ct.surrounding_material      = imaging_event.ct.surrounding_material,
      imaging_event.ct.xray_tube_type            = imaging_event.ct.xray_tube_type,
      imaging_event.ct.target_type               = imaging_event.ct.target_type,
      imaging_event.ct.detector_type             = imaging_event.ct.detector_type,
      imaging_event.ct.detector_pixels_x         = scan$NrPixelsX,
      imaging_event.ct.detector_pixel_size_x     = scan$PixelsizeX,
      imaging_event.ct.detector_pixels_y         = scan$NrPixelsY,
      imaging_event.ct.detector_pixel_size_y     = scan$PixelsizeY,
      imaging_event.ct.detector_configuration    = imaging_event.ct.detector_configuration,
      imaging_event.ct.source_object_distance    = scan$FOD,
      imaging_event.ct.source_detector_distance  = scan$FDD,
      imaging_event.ct.target_material           = imaging_event.ct.target_material,
      imaging_event.ct.rotation_number           = imaging_event.ct.rotation_number,
      imaging_event.ct.phase_contrast            = imaging_event.ct.phase_contrast,
      imaging_event.ct.optical_magnification     = imaging_event.ct.optical_magnification,
      imaging_event.ct.acquisition_type          = imaging_event.ct.acquisition_type,
      imaging_event.photogrammetry.focal_length_type  = imaging_event.photogrammetry.focal_length_type,
      imaging_event.photogrammetry.background_removal = imaging_event.photogrammetry.background_removal,
      imaging_event.photography.lens_make        = imaging_event.photography.lens_make,
      imaging_event.photography.lens_model       = imaging_event.photography.lens_model,
      imaging_event.photography.light_source     = imaging_event.photography.light_source,
      processing_event.creator                   = Creator,
      processing_event.date_created              = processing_event.date_created,
      processing_event.software                  = processing_event.software,
      processing_event.description               = processing_event.description,
      stringsAsFactors = FALSE
    )

    # Insert Uberon columns immediately after media.part if requested
    if (include_uberon) {
      part_idx <- which(colnames(row) == "media.part")
      row <- cbind(
        row[, seq_len(part_idx),             drop = FALSE],
        media.part_uberon_guid = uberon$guid,
        media.part_uberon_term = uberon$combined,
        row[, seq(part_idx + 1, ncol(row)),  drop = FALSE]
      )
    }

    row
  }

  # ── Scanner dispatch table ────────────────────────────────────────────────────
  scanner_config <- list(
    Phoenix = list(ext = ".pca",    parser = function(p) parse_phoenix(p)),
    Nikon   = list(ext = ".xtekct", parser = function(p) parse_nikon(p, exposure)),
    Bruker  = list(ext = ".log",    parser = function(p) parse_bruker(p))
  )

  cfg <- scanner_config[[Scanning.system]]
  if (is.null(cfg)) stop("Scanning.system must be 'Phoenix', 'Nikon', or 'Bruker'.")

  file_list <- list.files(path = DIRECTORY, pattern = paste0("\\", cfg$ext, "$"))
  if (length(file_list) == 0)
    stop("No ", cfg$ext, " files found in: ", DIRECTORY)

  # ── Persistent on-disk Uberon cache ──────────────────────────────────────────
  if (include_uberon) {
    cache_file   <- file.path(DIRECTORY, "uberon_cache.rds")
    uberon_cache <- if (file.exists(cache_file)) {
      message("Loading cached Uberon lookups from: ", cache_file)
      list2env(readRDS(cache_file),
               envir = new.env(hash = TRUE, parent = emptyenv()))
    } else {
      new.env(hash = TRUE, parent = emptyenv())
    }
  }

  # ── Main loop ─────────────────────────────────────────────────────────────────
  Matrix1     <- vector("list", length(file_list))
  missing_log <- vector("list", length(file_list))

  for (i in seq_along(file_list)) {
    Sys.sleep(0.1)
    pct     <- round(i / length(file_list) * 100, 2)
    DWCTrip <- file_list[i]
    message(pct, "% parsing ", DWCTrip)

    zip_name  <- sub(paste0("\\", cfg$ext, "$"), ".zip", DWCTrip)
    base      <- sub(paste0("\\", cfg$ext, "$"), "",     DWCTrip)
    parts     <- as.list(unlist(strsplit(base, split = Delimiter1)))

    parsed    <- parse_accession(parts, Name.system, AddAccessionFirst,
                                 AddAccessionLast)
    bio_info  <- query_gbif(parsed$AccessionNo, Institution, CollectionCode)
    scan_info <- cfg$parser(file.path(DIRECTORY, file_list[i]))

    # Only query Uberon if include_uberon is TRUE
    if (include_uberon) {
      uberon_info <- lookup_uberon(parsed$media.part, uberon_cache)
      if (!uberon_info$matched &&
          !tolower(trimws(parsed$media.part)) %in%
          c("entire specimen", "", "na")) {
        warning("No Uberon match for part '", parsed$media.part,
                "' in file: ", DWCTrip, " \u2014 raw string kept.",
                call. = FALSE)
      }
    } else {
      uberon_info <- list(guid = NULL, label = NULL,
                          combined = NULL, matched = FALSE)
    }

    missing_log[[i]] <- if (bio_info$gbifID == "") {
      data.frame(
        file             = DWCTrip,
        institution_code = Institution,
        collection_code  = CollectionCode,
        catalog_number   = parsed$AccessionNo,
        stringsAsFactors = FALSE
      )
    } else {
      NULL
    }

    Matrix1[[i]] <- build_row(zip_name, parsed$AccessionNo,
                              parsed$media.part, uberon_info,
                              bio_info, scan_info)
  }

  Matrix1 <- do.call(rbind, Matrix1)

  # ── Save updated Uberon cache to disk ─────────────────────────────────────────
  if (include_uberon) {
    saveRDS(as.list(uberon_cache), file = cache_file)
    message("Uberon cache saved to: ", cache_file)
  }

  # ── Post-processing ───────────────────────────────────────────────────────────
  Matrix1$biological_specimen.latitude  <- gsub("^NA$", "",
                                                Matrix1$biological_specimen.latitude)
  Matrix1$biological_specimen.longitude <- gsub("^NA$", "",
                                                Matrix1$biological_specimen.longitude)
  Matrix1$biological_specimen.date_created <- gsub(
    "T00:00:00\\.00:00|^NA$", "", Matrix1$biological_specimen.date_created)

  # ── Drop GBIF ID column from output if not wanted ─────────────────────────────
  if (!include_gbif_id) Matrix1$biological_specimen.gbif_id <- NULL

  # ── GBIF summary ──────────────────────────────────────────────────────────────
  missing_records <- do.call(rbind, Filter(Negate(is.null), missing_log))
  dir_folder      <- gsub("/", "", as.character(DIRECTORY))

  message("\n\u2500\u2500 GBIF Summary ",
          paste(rep("\u2500", 45), collapse = ""))
  if (!is.null(missing_records) && nrow(missing_records) > 0) {
    n_missing <- nrow(missing_records)
    n_total   <- length(file_list)
    message(n_missing, " of ", n_total,
            " specimen(s) had no GBIF record:\n")
    header <- sprintf("  %-40s %-8s %-12s %-20s",
                      "File", "Inst", "Collection", "Catalog No.")
    spacer <- paste0("  ", strrep("-", nchar(header) - 2))
    message(header)
    message(spacer)
    for (j in seq_len(nrow(missing_records))) {
      message(sprintf("  %-40s %-8s %-12s %-20s",
                      missing_records$file[j],
                      missing_records$institution_code[j],
                      missing_records$collection_code[j],
                      missing_records$catalog_number[j]))
    }
    message(spacer)
    message("  These rows have been left blank \u2014 ",
            "fill in specimen data manually.\n")
    missing_gbif_file <- file.path(DIRECTORY,
                                   paste(dir_folder,
                                         "missing gbif records.csv"))
    utils::write.csv(missing_records, file = missing_gbif_file,
                     row.names = FALSE)
    message("  Missing records saved to: ", missing_gbif_file, "\n")
  } else {
    message("  All ", length(file_list),
            " specimen(s) matched a GBIF record.\n")
  }

  # ── Uberon summary ────────────────────────────────────────────────────────────
  if (include_uberon) {
    uberon_results <- data.frame(
      file        = Matrix1$media.media_file,
      raw_part    = Matrix1$media.part,
      uberon_guid = Matrix1$media.part_uberon_guid,
      uberon_term = Matrix1$media.part_uberon_term,
      stringsAsFactors = FALSE
    )

    unmatched_parts <- uberon_results[
      uberon_results$uberon_guid == "" &
        !tolower(trimws(uberon_results$raw_part)) %in%
        c("entire specimen", "", "na"), ]
    matched_parts <- uberon_results[uberon_results$uberon_guid != "", ]

    message("\n\u2500\u2500 Uberon Summary ",
            paste(rep("\u2500", 44), collapse = ""))
    message("  Matched:   ", nrow(matched_parts),  " part(s)")
    message("  Unmatched: ", nrow(unmatched_parts), " part(s)\n")

    if (nrow(unmatched_parts) > 0) {
      header <- sprintf("  %-40s %-25s", "File", "Raw Part String")
      spacer <- paste0("  ", strrep("-", nchar(header) - 2))
      message(header)
      message(spacer)
      for (j in seq_len(nrow(unmatched_parts))) {
        message(sprintf("  %-40s %-25s",
                        unmatched_parts$file[j],
                        unmatched_parts$raw_part[j]))
      }
      message(spacer)
      unmatched_uberon_file <- file.path(DIRECTORY,
                                         paste(dir_folder,
                                               "unmatched uberon parts.csv"))
      utils::write.csv(unmatched_parts, file = unmatched_uberon_file,
                       row.names = FALSE)
      message("  Unmatched parts saved to: ", unmatched_uberon_file, "\n")
    } else {
      message("  All part(s) matched a Uberon term.\n")
    }
  }

  # ── Write output ──────────────────────────────────────────────────────────────
  file_name <- file.path(DIRECTORY,
                         paste(dir_folder, "morphosource batch.xlsx"))
  openxlsx::write.xlsx(Matrix1, file = file_name, rowNames = FALSE)
  message("Output saved to: ", file_name)

  return(invisible(Matrix1))
}
