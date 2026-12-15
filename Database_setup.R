# Database_setup.R
# Prepare a persistent DuckDB database for statistical modelling
# Compatible with local RStudio and Oxford ARC HPC

library(DBI)
library(duckdb)

# Define project-relative data directory

data_dir <- "parsegbif_sem_identificacao_2025 v2"

# Identified specimens

file_identified <- file.path(
  data_dir,
  "top100_registros_identificados_campos_analise.csv"
)

# Unidentified specimens

file_unidentified <- file.path(
  data_dir,
  "top100_registros_nao_identificados_campos_analise.csv"
)

# Verify that both datasets exist

stopifnot(file.exists(file_identified))
stopifnot(file.exists(file_unidentified))

# Display absolute file paths for verification

print(normalizePath(file_identified))
print(normalizePath(file_unidentified))

# Create a directory for the database

dir.create(
  "database",
  showWarnings = FALSE
)

# Define the database file path

db_path <- file.path(
  "database",
  "specimens.duckdb"
)

# Connect to a persistent DuckDB database

con <- dbConnect(
  duckdb::duckdb(),
  dbdir = db_path,
  read_only = FALSE
)

# Check that the connection is valid

dbIsValid(con)

# Check the database file location

print(normalizePath(db_path))

# Combine identified and unidentified specimens

dbExecute(
  con,
  "CREATE OR REPLACE TABLE specimens AS

   SELECT *, 1 AS identified
   FROM read_csv(?, all_varchar = true)

   UNION ALL BY NAME

   SELECT *, 0 AS identified
   FROM read_csv(?, all_varchar = true)",
  
  params = list(
    file_identified,
    file_unidentified
  )
)

# Confirm that the table exists

print(dbListTables(con))

# Validate the combined dataset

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

# Validate counts against previously established totals

stopifnot(
  sum(combined_counts$total) == 24603269,
  
  combined_counts$total[
    combined_counts$identified == 0
  ] == 2389072,
  
  combined_counts$total[
    combined_counts$identified == 1
  ] == 22214197
)

print("Specimen counts successfully validated.")

# Close the database connection <- verification step

dbDisconnect(con, shutdown = TRUE)

# Reopen the existing database

con <- dbConnect(
  duckdb::duckdb(),
  dbdir = db_path,
  read_only = TRUE
)

# Verify that the specimens table still exists

print(dbListTables(con))

# Verify that the records are still present

reopened_count <- dbGetQuery(
  con,
  "SELECT COUNT(*) AS total FROM specimens"
)

print(reopened_count)

stopifnot(reopened_count$total == 24603269)

print("Persistent database successfully verified.")
#Closing the database

dbDisconnect(con, shutdown = TRUE)
