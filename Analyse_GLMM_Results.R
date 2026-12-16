# Analyse_GLMM_Results.R
# Diagnostics and interpretation of the fitted GLMM

library(glmmTMB)
library(splines)

# Locate the successfully converged model

model_path <- file.path(
  "results",
  "attempt_3_converged",
  "model_genus_year_collection.rds"
)

# Check that the saved model exists

stopifnot(file.exists(model_path))

# Load the fitted model

model <- readRDS(model_path)

# Verify convergence

stopifnot(
  model$fit$convergence == 0,
  isTRUE(model$sdr$pdHess)
)

print("Converged model successfully loaded.")

# Inspect the model

print(summary(model))

# Check the number of grouped observations

print(nobs(model))

stopifnot(nobs(model) == 1800206)

# Check for overdispersion using Pearson residuals

pearson_residuals <- residuals(
  model,
  type = "pearson"
)

# Calculate Pearson chi-squared statistic

pearson_chisq <- sum(pearson_residuals^2)

# Residual degrees of freedom

residual_df <- df.residual(model)

# Calculate dispersion ratio

dispersion_ratio <- pearson_chisq / residual_df

# Display results

dispersion_results <- data.frame(
  pearson_chisq = pearson_chisq,
  residual_df = residual_df,
  dispersion_ratio = dispersion_ratio
)

print(dispersion_results)

# Save diagnostic results

write.csv(
  dispersion_results,
  "results/attempt_3_converged/dispersion_diagnostics.csv",
  row.names = FALSE
)

# Investigate residual variation by genus

model_frame <- model.frame(model)

# Extract the observed counts from the fitted model

observed_counts <- model.response(model_frame)

# Create a residual diagnostic dataframe

residual_data <- data.frame(
  genus = model_frame$genus,
  collection = model_frame$collection,
  n_identified = observed_counts[, 1],
  n_unidentified = observed_counts[, 2],
  pearson_squared = pearson_residuals^2,
  n_groups = 1
)

# Check that all observations are represented

stopifnot(
  nrow(residual_data) == 1800206,
  sum(residual_data$n_identified +
        residual_data$n_unidentified) == 22365251
)

# Summarise residual variation by genus

genus_dispersion <- aggregate(
  cbind(
    pearson_squared,
    n_groups,
    n_identified,
    n_unidentified
  ) ~ genus,
  data = residual_data,
  FUN = sum
)

# Calculate total specimen counts

genus_dispersion$total_specimens <-
  genus_dispersion$n_identified +
  genus_dispersion$n_unidentified

# Calculate mean squared Pearson residual

genus_dispersion$dispersion_ratio <-
  genus_dispersion$pearson_squared /
  genus_dispersion$n_groups

# Rank genera from highest to lowest residual variation

genus_dispersion <- genus_dispersion[
  order(genus_dispersion$dispersion_ratio,
        decreasing = TRUE),
]

# Display results

print(head(genus_dispersion, 15))
print(tail(genus_dispersion, 15))

# Save results

write.csv(
  genus_dispersion,
  "results/attempt_3_converged/genus_dispersion.csv",
  row.names = FALSE
)

# Investigate dispersion by group size

residual_data$group_size <-
  residual_data$n_identified +
  residual_data$n_unidentified

# Categorise groups by number of specimens

residual_data$size_category <- cut(
  residual_data$group_size,
  breaks = c(0, 1, 5, 10, 50, 100, 500, 1000, Inf),
  labels = c(
    "1",
    "2-5",
    "6-10",
    "11-50",
    "51-100",
    "101-500",
    "501-1000",
    "1001+"
  )
)

# Summarise residual variation by group size

size_dispersion <- aggregate(
  cbind(
    pearson_squared,
    n_groups,
    group_size
  ) ~ size_category,
  data = residual_data,
  FUN = sum
)

# Calculate dispersion ratio

size_dispersion$dispersion_ratio <-
  size_dispersion$pearson_squared /
  size_dispersion$n_groups

print(size_dispersion)

# Save results

write.csv(
  size_dispersion,
  "results/attempt_3_converged/group_size_dispersion.csv",
  row.names = FALSE
)

# Investigate residual variation by herbarium

herbarium_dispersion <- aggregate(
  cbind(
    pearson_squared,
    n_groups,
    n_identified,
    n_unidentified
  ) ~ collection,
  data = residual_data,
  FUN = sum
)

herbarium_dispersion$total_specimens <-
  herbarium_dispersion$n_identified +
  herbarium_dispersion$n_unidentified

herbarium_dispersion$dispersion_ratio <-
  herbarium_dispersion$pearson_squared /
  herbarium_dispersion$n_groups

herbarium_dispersion$mean_group_size <-
  herbarium_dispersion$total_specimens /
  herbarium_dispersion$n_groups

# Restrict descriptive ranking to well-represented herbaria

herbarium_dispersion_large <- subset(
  herbarium_dispersion,
  total_specimens >= 1000 & n_groups >= 100
)

herbarium_dispersion_large <- herbarium_dispersion_large[
  order(
    herbarium_dispersion_large$dispersion_ratio,
    decreasing = TRUE
  ),
]

print(head(herbarium_dispersion_large, 15))
print(tail(herbarium_dispersion_large, 15))

# Save results for all herbaria

write.csv(
  herbarium_dispersion,
  "results/attempt_3_converged/herbarium_dispersion.csv",
  row.names = FALSE
)
