here::i_am("scripts/source-01-ALUM-data.R")
data_url <- 'https://www.agriculture.gov.au/sites/default/files/documents/NLUM_v7_1_250m_ALUMV8_2020_21_alb_20260814.zip'

gisdata_dir <- here::here("data/source-data")
dir.create(gisdata_dir, recursive = TRUE, showWarnings = FALSE)

zip_file <- here::here(gisdata_dir, basename(data_url))
curl::curl_download(data_url, zip_file, quiet = FALSE, mode = "wb")

unzip(zipfile = zip_file, exdir = gisdata_dir, overwrite = TRUE)
