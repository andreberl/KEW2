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

