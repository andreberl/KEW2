# Fit_GLMM_HPC.R
# Mixed-effects modelling of species-level identification

library(DBI)
library(duckdb)
library(glmmTMB)
library(splines)

# Locate the existing database

db_path <- file.path(
  "database",
  "specimens.duckdb"
)

# Check that the database exists

stopifnot(file.exists(db_path))

# Connect to the database in read-only mode

con <- dbConnect(
  duckdb::duckdb(),
  dbdir = db_path,
  read_only = TRUE
)

# Validate the database contents

stopifnot(dbExistsTable(con, "specimens"))

record_count <- dbGetQuery(
  con,
  "SELECT COUNT(*) AS total FROM specimens"
)

print(record_count)

stopifnot(record_count$total == 24603269)

#create dataframe

genus_year_collection_data <- dbGetQuery(
  con,
  "SELECT
     UPPER(TRIM(genus)) AS genus,

     TRY_CAST(Ctrl_year AS INTEGER)
       AS collection_year,

     NULLIF(
       UPPER(TRIM(Ctrl_collectionCodeStandalize)),
       ''
     ) AS collection,

     COUNT(*) FILTER (WHERE identified = 1)
       AS n_identified,

     COUNT(*) FILTER (WHERE identified = 0)
       AS n_unidentified

   FROM specimens

   WHERE genus IS NOT NULL
     AND TRIM(genus) != ''
     AND Ctrl_collectionCodeStandalize IS NOT NULL
     AND TRIM(Ctrl_collectionCodeStandalize) != ''

   GROUP BY genus, collection_year, collection"
)

genus_year_collection_data$year_missing <- factor(
  ifelse(
    is.na(genus_year_collection_data$collection_year),
    "Missing",
    "Present"
  ),
  levels = c("Present", "Missing")
)

# Validate grouped modelling data

stopifnot(
  nrow(genus_year_collection_data) == 1800206,
  
  sum(genus_year_collection_data$n_identified) +
    sum(genus_year_collection_data$n_unidentified) == 22365251,
  
  length(unique(genus_year_collection_data$genus)) == 100,
  
  length(unique(genus_year_collection_data$collection)) == 1643,
  
  sum(
    genus_year_collection_data$n_identified[
      genus_year_collection_data$year_missing == "Missing"
    ]
  ) == 4744150,
  
  sum(
    genus_year_collection_data$n_unidentified[
      genus_year_collection_data$year_missing == "Missing"
    ]
  ) == 675687
)

print("Grouped specimen counts successfully validated.")

#Preparing catagorical variabls

genus_year_collection_data$genus <- factor(
  genus_year_collection_data$genus
)

genus_year_collection_data$collection <- factor(
  genus_year_collection_data$collection
)

genus_year_collection_data$year_scaled <-
  (genus_year_collection_data$collection_year - 1900) / 10

# Identify rows with known collection years

known_year <- !is.na(
  genus_year_collection_data$year_scaled
)

# Construct the natural cubic spline using known years

year_spline <- ns(
  genus_year_collection_data$year_scaled[known_year],
  df = 4
)

# Centre the spline at 1900 (scaled year = 0)

reference_spline <- predict(
  year_spline,
  newx = 0
)

year_spline_centred <- sweep(
  year_spline,
  MARGIN = 2,
  STATS = as.numeric(reference_spline),
  FUN = "-"
)

# Create four spline variables

for (i in 1:4) {
  
  column_name <- paste0("year_spline_", i)
  
  genus_year_collection_data[[column_name]] <- 0
  
  genus_year_collection_data[[column_name]][known_year] <-
    year_spline_centred[, i]
}


# Validate spline variables

stopifnot(
  all(
    is.finite(
      as.matrix(
        genus_year_collection_data[
          paste0("year_spline_", 1:4)
        ]
      )
    )
  )
)

print("Spline variables successfully validated.")

#Closing the database
dbDisconnect(con, shutdown = TRUE)

# Fit the mixed-effects model

print("Starting mixed-effects model.")
model_start <- Sys.time()
print(model_start)

model_genus_year_collection <- glmmTMB(
  cbind(n_identified, n_unidentified) ~
    genus +
    year_missing +
    year_spline_1 +
    year_spline_2 +
    year_spline_3 +
    year_spline_4 +
    (1 | collection),
  
  data = genus_year_collection_data,
  family = betabinomial(link = "logit"),
  sparseX = c(cond = TRUE),
  na.action = na.fail,
  
  control = glmmTMBControl(
    parallel = as.integer(
      Sys.getenv("SLURM_CPUS_PER_TASK", unset = "1")
    ),
    optCtrl = list(
      iter.max = 1000,
      eval.max = 1000
    )
  )
)

model_end <- Sys.time()

print("Model fitting complete.")
print(model_end)
print(model_end - model_start)

#Saving the model
# Create results directory if it does not exist

dir.create("results/beta_binomial", recursive = TRUE, showWarnings = FALSE)

# Save the fitted mixed-effects model

saveRDS(
  model_genus_year_collection,
  file = "results/beta_binomial/model_genus_year_collection.rds"
)

print("Model successfully saved.")

#Saving the diagnostics
# Check model convergence

print(model_genus_year_collection$fit$convergence)

# Check positive-definite Hessian

print(model_genus_year_collection$sdr$pdHess)

# Save model summary and diagnostics

capture.output(
  {
    print(summary(model_genus_year_collection))
    
    print("Convergence code:")
    print(model_genus_year_collection$fit$convergence)
    
    print("Positive-definite Hessian:")
    print(model_genus_year_collection$sdr$pdHess)
    
    print("Random effect variance:")
    print(VarCorr(model_genus_year_collection))
    
    print("Session information:")
    print(sessionInfo())
  },
  file = "results/beta_binomial/model_genus_year_collection_summary.txt"
)

#Saving spline specification
saveRDS(
  list(
    knots = attr(year_spline, "knots"),
    boundary_knots = attr(year_spline, "Boundary.knots"),
    intercept = attr(year_spline, "intercept"),
    reference_spline = reference_spline,
    reference_year = 1900,
    year_scale = 10
  ),
  file = "results/beta_binomial/year_spline_specification.rds"
)

print("Analysis complete.")


