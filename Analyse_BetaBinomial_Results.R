# Analyse_BetaBinomial_Results.R
# Diagnostics for the fitted beta-binomial GLMM

library(glmmTMB)
library(splines)

# Locate the saved model

model_path <- file.path(
  "results",
  "beta_binomial",
  "model_genus_year_collection.rds"
)

stopifnot(file.exists(model_path))

# Load the fitted model

model <- readRDS(model_path)

# Verify model convergence

stopifnot(
  model$fit$convergence == 0,
  isTRUE(model$sdr$pdHess),
  family(model)$family == "betabinomial",
  nobs(model) == 1800206
)

print("Converged beta-binomial model successfully loaded.")

# Extract the estimated dispersion parameter

phi <- sigma(model)

print(phi)

# Calculate implied within-group correlation

rho <- 1 / (1 + phi)

print(rho)

# Extract the data used to fit the model

model_frame <- model.frame(model)

observed_counts <- model.response(model_frame)

n_identified <- observed_counts[, 1]

n_unidentified <- observed_counts[, 2]

group_size <- n_identified + n_unidentified

# Extract fitted identification probabilities
# Including herbarium random effects

predicted_probability <- fitted(model)

# Validate the extracted data

stopifnot(
  length(group_size) == 1800206,
  sum(group_size) == 22365251,
  length(predicted_probability) == length(group_size),
  all(group_size > 0),
  all(is.finite(predicted_probability)),
  all(predicted_probability > 0),
  all(predicted_probability < 1)
)

print("Observed and predicted values successfully validated.")

# Calculate expected identified specimen counts

expected_identified <-
  group_size * predicted_probability

# Calculate beta-binomial variance

expected_variance <-
  group_size *
  predicted_probability *
  (1 - predicted_probability) *
  (1 + (group_size - 1) * rho)

# Validate expected variance

stopifnot(
  all(is.finite(expected_variance)),
  all(expected_variance > 0)
)

# Calculate Pearson residuals

pearson_residuals <-
  (n_identified - expected_identified) /
  sqrt(expected_variance)

# Calculate overall Pearson dispersion

pearson_chisq <- sum(pearson_residuals^2)

residual_df <- df.residual(model)

dispersion_ratio <- pearson_chisq / residual_df

# Summarise diagnostic results

dispersion_results <- data.frame(
  phi = phi,
  rho = rho,
  pearson_chisq = pearson_chisq,
  residual_df = residual_df,
  dispersion_ratio = dispersion_ratio
)

print(dispersion_results)

# Save diagnostic results

write.csv(
  dispersion_results,
  "results/beta_binomial/dispersion_diagnostics.csv",
  row.names = FALSE
)

# Investigate beta-binomial residual variation

residual_data <- data.frame(
  genus = model_frame$genus,
  collection = model_frame$collection,
  n_identified = n_identified,
  n_unidentified = n_unidentified,
  group_size = group_size,
  pearson_squared = pearson_residuals^2,
  n_groups = 1
)

# Use the same group-size categories as before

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

size_dispersion$dispersion_ratio <-
  size_dispersion$pearson_squared /
  size_dispersion$n_groups

print(size_dispersion)

# Save results

write.csv(
  size_dispersion,
  "results/beta_binomial/group_size_dispersion.csv",
  row.names = FALSE
)

# Investigate beta-binomial dispersion by genus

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

# Calculate mean group size

genus_dispersion$mean_group_size <-
  genus_dispersion$total_specimens /
  genus_dispersion$n_groups

# Rank genera by residual dispersion

genus_dispersion <- genus_dispersion[
  order(
    genus_dispersion$dispersion_ratio,
    decreasing = TRUE
  ),
]

print(head(genus_dispersion, 15))
print(tail(genus_dispersion, 15))

# Save results

write.csv(
  genus_dispersion,
  "results/beta_binomial/genus_dispersion.csv",
  row.names = FALSE
)

# Investigate beta-binomial dispersion by herbarium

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

# Apply the same descriptive thresholds as before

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
  "results/beta_binomial/herbarium_dispersion.csv",
  row.names = FALSE
)

# Investigate model calibration

residual_data$predicted_probability <-
  predicted_probability

residual_data$expected_identified <-
  expected_identified

# Group observations by predicted identification probability

residual_data$probability_category <- cut(
  residual_data$predicted_probability,
  breaks = seq(0, 1, by = 0.1),
  include.lowest = TRUE
)

# Summarise observed and predicted identification

calibration_data <- aggregate(
  cbind(
    n_identified,
    expected_identified,
    group_size,
    n_groups
  ) ~ probability_category,
  data = residual_data,
  FUN = sum
)

# Observed identification probability

calibration_data$observed_probability <-
  calibration_data$n_identified /
  calibration_data$group_size

# Predicted identification probability

calibration_data$predicted_probability <-
  calibration_data$expected_identified /
  calibration_data$group_size

# Difference between observed and predicted

calibration_data$prediction_difference <-
  calibration_data$observed_probability -
  calibration_data$predicted_probability

print(calibration_data)

# Save calibration results

write.csv(
  calibration_data,
  "results/beta_binomial/calibration_diagnostics.csv",
  row.names = FALSE
)

# Investigate group-weighted calibration

residual_data$observed_probability <-
  residual_data$n_identified /
  residual_data$group_size

# Give each grouped observation equal weight

group_calibration <- aggregate(
  cbind(
    observed_probability,
    predicted_probability
  ) ~ probability_category,
  data = residual_data,
  FUN = mean
)

# Calculate prediction differences

group_calibration$prediction_difference <-
  group_calibration$observed_probability -
  group_calibration$predicted_probability

print(group_calibration)

# Save results

write.csv(
  group_calibration,
  "results/beta_binomial/group_calibration.csv",
  row.names = FALSE
)