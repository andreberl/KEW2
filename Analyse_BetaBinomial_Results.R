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