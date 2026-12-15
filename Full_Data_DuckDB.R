
library(DBI)
library(duckdb)

con <- dbConnect(duckdb::duckdb())


# File containing species-level identified specimens
file_identified <- "~/Kew_2_Git_Workspace/parsegbif_sem_identificacao_2025 v2/top100_registros_identificados_campos_analise.csv"

# File containing genus-level unidentified specimens
file_unidentified <- "~/Kew_2_Git_Workspace/parsegbif_sem_identificacao_2025 v2/top100_registros_nao_identificados_campos_analise.csv"

# Check that both files exist
file.exists(file_identified)
file.exists(file_unidentified)




# Preview only 10 rows
unidentified_preview <- dbGetQuery(
  con,
  "SELECT *
   FROM read_csv(
     ?,
     all_varchar = true
   )
   LIMIT 10",
  params = list(path.expand(file_unidentified))
)

View(unidentified_preview)

#Preview identified

identified_preview <- dbGetQuery(
  con,
  "SELECT *
   FROM read_csv(
     ?,
     all_varchar = true
   )
   LIMIT 10",
  params = list(path.expand(file_identified))
)

View(identified_preview)




# Count identified specimens
n_identified <- dbGetQuery(
  con,
  "SELECT COUNT(*) AS total
   FROM read_csv(?, all_varchar = true)",
  params = list(path.expand(file_identified))
)

# Count unidentified specimens
n_unidentified <- dbGetQuery(
  con,
  "SELECT COUNT(*) AS total
   FROM read_csv(?, all_varchar = true)",
  params = list(path.expand(file_unidentified))
)

print(n_identified)
print(n_unidentified)

#Percent unidentified
total <- n_identified$total + n_unidentified$total

percentage_unidentified <-
  (n_unidentified$total / total) * 100

print(percentage_unidentified)

#Grouping the unidentified counts by genus, like the top100_genera dataset

genus_counts <- dbGetQuery(
  con,
  "SELECT
     UPPER(TRIM(genus)) AS genus,
     COUNT(*) AS unidentified_specimens
   FROM read_csv(
     ?,
     all_varchar = true
   )
   WHERE genus IS NOT NULL
     AND TRIM(genus) != ''
   GROUP BY UPPER(TRIM(genus))
   ORDER BY unidentified_specimens DESC",
  params = list(path.expand(file_unidentified))
)

genus_counts$genus <- paste0(
  substr(genus_counts$genus, 1, 1),
  tolower(substr(genus_counts$genus, 2,
                 nchar(genus_counts$genus)))
)

View(genus_counts)

#Viewing the identified counts by genus
id_genus_counts <- dbGetQuery(
  con,
  "SELECT
     UPPER(TRIM(genus)) AS genus,
     COUNT(*) AS identified_specimens
   FROM read_csv(
     ?,
     all_varchar = true
   )
   WHERE genus IS NOT NULL
     AND TRIM(genus) != ''
   GROUP BY UPPER(TRIM(genus))
   ORDER BY identified_specimens DESC",
  params = list(path.expand(file_identified))
)

id_genus_counts$genus <- paste0(
  substr(id_genus_counts$genus, 1, 1),
  tolower(substr(id_genus_counts$genus, 2,
                 nchar(id_genus_counts$genus)))
)

View(id_genus_counts)


# Combine full identified and unidentified datasets

dbExecute(
  con,
  "CREATE OR REPLACE TABLE specimens AS

   SELECT *, 1 AS identified
   FROM read_csv(?, all_varchar = true)

   UNION ALL BY NAME

   SELECT *, 0 AS identified
   FROM read_csv(?, all_varchar = true)",
  
  params = list(
    path.expand(file_identified),
    path.expand(file_unidentified)
  )
)

# Count records by identification status

combined_counts <- dbGetQuery(
  con,
  "SELECT
     identified,
     COUNT(*) AS total
   FROM specimens
   GROUP BY identified
   ORDER BY identified"
)

print(combined_counts)


specimens_preview <- dbGetQuery(
  con,
  "SELECT * FROM specimens LIMIT 10"
)

View(specimens_preview)


# Check for duplicate GBIF IDs

duplicate_check <- dbGetQuery(
  con,
  "SELECT
     COUNT(*) AS total_records,
     COUNT(Ctrl_gbifID) AS nonmissing_ids,
     COUNT(DISTINCT Ctrl_gbifID) AS unique_gbif_ids
   FROM specimens"
)

print(duplicate_check)

# Prepare full specimen-level dataset --> for cleaning

specimen_data <- dbGetQuery(
  con,
  "SELECT * REPLACE (

     NULLIF(UPPER(TRIM(genus)), '') AS genus,

     TRY_CAST(Ctrl_year AS INTEGER)
       AS Ctrl_year,

     TRY_CAST(parseGBIF_decimalLatitude AS DOUBLE)
       AS parseGBIF_decimalLatitude,

     TRY_CAST(parseGBIF_decimalLongitude AS DOUBLE)
       AS parseGBIF_decimalLongitude

   )
   FROM specimens"
)


# Convert categorical variables to factors

factor_variables <- c(
  "genus",
  "Ctrl_family",
  "Ctrl_countryCode",
  "Ctrl_stateProvince",
  "Ctrl_collectionCodeStandalize"
)

specimen_data[factor_variables] <- lapply(
  specimen_data[factor_variables],
  factor
)

# Ensure response is an integer

specimen_data$identified <- as.integer(
  specimen_data$identified
)

# Inspect data structure

str(specimen_data)

# Exclude records with missing genus
# Only for this particular model

model_data <- subset(
  specimen_data,
  !is.na(genus)
)

model_data$genus <- droplevels(
  model_data$genus
)

# Check sample size

nrow(model_data)

# Check number of genera

nlevels(model_data$genus)

# Check identification status

table(model_data$identified)

genus_table <- table(
  model_data$genus,
  model_data$identified
)

View(as.data.frame.matrix(genus_table))

# Check for genera with only one outcome

genus_table[
  rowSums(genus_table == 0) > 0,
  ,
  drop = FALSE
]

