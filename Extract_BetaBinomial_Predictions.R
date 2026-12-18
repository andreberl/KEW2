# Extract_BetaBinomial_Predictions.R
# Biological interpretation of the beta-binomial GLMM

library(glmmTMB)
library(splines)

# Load the converged model

model_path <- file.path(
  "results",
  "beta_binomial_converged",
  "model_genus_year_collection.rds"
)

stopifnot(file.exists(model_path))

model <- readRDS(model_path)

# Validate the model

stopifnot(
  model$fit$convergence == 0,
  isTRUE(model$sdr$pdHess),
  family(model)$family == "betabinomial",
  nobs(model) == 1800206
)

# Extract the original modelling data

model_frame <- model.frame(model)

observed_counts <- model.response(model_frame)

# Extract fixed and random effects

fixed_effects <- fixef(model)$cond

herbarium_effects <- ranef(model)$cond$collection

# Create a separate output directory

output_dir <- "results/beta_binomial/predictions"

dir.create(
  output_dir,
  recursive = TRUE,
  showWarnings = FALSE
)

print("Model successfully loaded for prediction analysis.")

# Extract observed specimen counts

observed_data <- data.frame(
  genus = model_frame$genus,
  n_identified = observed_counts[, 1],
  n_unidentified = observed_counts[, 2]
)

# Summarise specimen counts by genus

genus_observed <- aggregate(
  cbind(n_identified, n_unidentified) ~ genus,
  data = observed_data,
  FUN = sum
)

# Calculate total specimen counts

genus_observed$total_specimens <-
  genus_observed$n_identified +
  genus_observed$n_unidentified

# Calculate observed identification proportions

genus_observed$observed_identification <-
  genus_observed$n_identified /
  genus_observed$total_specimens

genus_observed$observed_non_identification <-
  genus_observed$n_unidentified /
  genus_observed$total_specimens

# Validate observed genus counts

stopifnot(
  nrow(genus_observed) == 100,
  
  sum(genus_observed$total_specimens) == 22365251,
  
  sum(genus_observed$n_identified) == 20245032,
  
  sum(genus_observed$n_unidentified) == 2120219,
  
  all(
    abs(
      genus_observed$observed_identification +
        genus_observed$observed_non_identification - 1
    ) < 1e-10
  )
)

print("Observed genus counts successfully validated.")

# Save observed genus results

write.csv(
  genus_observed,
  file.path(output_dir, "genus_observed.csv"),
  row.names = FALSE
)

# Extract fitted log-odds, including herbarium effects

fitted_log_odds <- predict(
  model,
  type = "link",
  re.form = NULL
)

# Extract genus levels

genus_levels <- levels(model_frame$genus)

# Construct genus coefficient lookup

genus_coefficients <- setNames(
  numeric(length(genus_levels)),
  genus_levels
)

# Identify genus coefficients

genus_terms <- grep(
  "^genus",
  names(fixed_effects),
  value = TRUE
)

genus_coefficients[
  sub("^genus", "", genus_terms)
] <- fixed_effects[genus_terms]

# Validate coefficient lookup

stopifnot(
  length(genus_levels) == 100,
  length(genus_terms) == 99,
  all(is.finite(genus_coefficients)),
  length(fitted_log_odds) == nrow(model_frame)
)

# Remove the original genus contribution

reference_log_odds <-
  fitted_log_odds -
  genus_coefficients[as.character(model_frame$genus)]

# Calculate standardised predictions for each genus

genus_adjusted <- data.frame(
  genus = genus_levels,
  
  adjusted_identification = vapply(
    genus_levels,
    function(g) {
      
      predicted <- plogis(
        reference_log_odds +
          genus_coefficients[g]
      )
      
      mean(predicted)
    },
    numeric(1)
  )
)

# Calculate adjusted non-identification probability

genus_adjusted$adjusted_non_identification <-
  1 - genus_adjusted$adjusted_identification

# Validate predictions

stopifnot(
  nrow(genus_adjusted) == 100,
  all(is.finite(genus_adjusted$adjusted_identification)),
  all(genus_adjusted$adjusted_identification > 0),
  all(genus_adjusted$adjusted_identification < 1)
)

print("Adjusted genus predictions successfully calculated.")

# Combine observed and adjusted identification results

genus_results <- merge(
  genus_observed,
  genus_adjusted,
  by = "genus"
)

# Calculate difference between adjusted and observed rates

genus_results$adjustment_difference <-
  genus_results$adjusted_identification -
  genus_results$observed_identification

# Rank genera from lowest to highest identification

genus_results$observed_rank <- rank(
  genus_results$observed_identification,
  ties.method = "min"
)

genus_results$adjusted_rank <- rank(
  genus_results$adjusted_identification,
  ties.method = "min"
)

# Sort by adjusted identification probability

genus_results <- genus_results[
  order(genus_results$adjusted_identification),
]

print(head(genus_results, 15))
print(tail(genus_results, 15))

# Save combined results

write.csv(
  genus_results,
  file.path(output_dir, "genus_adjusted_results.csv"),
  row.names = FALSE
)

# Calculate group-weighted observed identification

observed_data$group_size <-
  observed_data$n_identified +
  observed_data$n_unidentified

observed_data$group_identification <-
  observed_data$n_identified /
  observed_data$group_size

genus_group_observed <- aggregate(
  group_identification ~ genus,
  data = observed_data,
  FUN = mean
)

names(genus_group_observed)[2] <-
  "observed_group_identification"

# Combine with existing genus results

genus_results <- merge(
  genus_results,
  genus_group_observed,
  by = "genus"
)

# Difference associated with changing weighting

genus_results$weighting_difference <-
  genus_results$observed_group_identification -
  genus_results$observed_identification

# Difference associated with model adjustment

genus_results$model_adjustment_difference <-
  genus_results$adjusted_identification -
  genus_results$observed_group_identification

# Validate the decomposition

stopifnot(
  nrow(genus_results) == 100,
  all(
    abs(
      genus_results$weighting_difference +
        genus_results$model_adjustment_difference -
        genus_results$adjustment_difference
    ) < 1e-10
  )
)

# Sort by adjusted identification probability

genus_results <- genus_results[
  order(genus_results$adjusted_identification),
]

# Display the three identification measures

print(
  genus_results[, c(
    "genus",
    "observed_identification",
    "observed_group_identification",
    "adjusted_identification",
    "weighting_difference",
    "model_adjustment_difference"
  )]
)

# Save expanded results separately

write.csv(
  genus_results,
  file.path(
    output_dir,
    "genus_weighting_comparison.csv"
  ),
  row.names = FALSE
)

# Extract fixed-effect estimates and uncertainty

coefficient_table <- summary(model)$coefficients$cond

fixed_effect_results <- data.frame(
  term = rownames(coefficient_table),
  estimate = coefficient_table[, "Estimate"],
  standard_error = coefficient_table[, "Std. Error"],
  p_value = coefficient_table[, "Pr(>|z|)"],
  row.names = NULL
)

# Calculate 95% Wald confidence intervals

fixed_effect_results$lower_log_odds <-
  fixed_effect_results$estimate -
  1.96 * fixed_effect_results$standard_error

fixed_effect_results$upper_log_odds <-
  fixed_effect_results$estimate +
  1.96 * fixed_effect_results$standard_error

# Convert to the odds scale

fixed_effect_results$odds_ratio <-
  exp(fixed_effect_results$estimate)

fixed_effect_results$lower_odds_ratio <-
  exp(fixed_effect_results$lower_log_odds)

fixed_effect_results$upper_odds_ratio <-
  exp(fixed_effect_results$upper_log_odds)

# Save fixed-effect results

write.csv(
  fixed_effect_results,
  file.path(output_dir, "fixed_effect_results.csv"),
  row.names = FALSE
)

print("Fixed-effect estimates and confidence intervals saved.")

# Calculate uncertainty in standardised genus predictions

# Extract fixed-effect covariance matrix

fixed_vcov <- as.matrix(vcov(model)$cond)

# Construct the fixed-effect design matrix

X <- model.matrix(
  model,
  component = "cond"
)

# Ensure coefficient ordering is consistent

X <- X[, names(fixed_effects), drop = FALSE]

fixed_vcov <- fixed_vcov[
  names(fixed_effects),
  names(fixed_effects),
  drop = FALSE
]

# Identify genus columns

genus_columns <- grep(
  "^genus",
  colnames(X)
)

# Remove original genus contributions

X[, genus_columns] <- 0

# Validate matrix dimensions

stopifnot(
  nrow(X) == nrow(model_frame),
  ncol(X) == length(fixed_effects),
  all(is.finite(fixed_vcov))
)

print("Reference design matrix successfully constructed.")

# Calculate standard errors using the delta method

genus_probability_se <- vapply(
  genus_levels,
  function(g) {
    
    # Standardised predicted probabilities
    
    p <- plogis(
      reference_log_odds +
        genus_coefficients[g]
    )
    
    # Derivative of the inverse-logit function
    
    derivative <- p * (1 - p)
    
    # Calculate average prediction gradient
    
    gradient <- as.numeric(
      crossprod(X, derivative)
    ) / length(p)
    
    names(gradient) <- names(fixed_effects)
    
    # Add the contribution of the selected genus
    
    genus_term <- paste0("genus", g)
    
    if (genus_term %in% names(gradient)) {
      gradient[genus_term] <- mean(derivative)
    }
    
    # Propagate fixed-effect uncertainty
    
    variance <- as.numeric(
      crossprod(
        gradient,
        fixed_vcov %*% gradient
      )
    )
    
    sqrt(variance)
  },
  numeric(1)
)

stopifnot(
  all(is.finite(genus_probability_se)),
  all(genus_probability_se > 0)
)

# Add standard errors to genus results

genus_results$adjusted_se <-
  genus_probability_se[
    as.character(genus_results$genus)
  ]

# Calculate confidence intervals on the logit scale

adjusted_logit <- qlogis(
  genus_results$adjusted_identification
)

adjusted_logit_se <-
  genus_results$adjusted_se /
  (
    genus_results$adjusted_identification *
      (1 - genus_results$adjusted_identification)
  )

# Transform confidence intervals back to probabilities

genus_results$adjusted_lower_95 <- plogis(
  adjusted_logit - 1.96 * adjusted_logit_se
)

genus_results$adjusted_upper_95 <- plogis(
  adjusted_logit + 1.96 * adjusted_logit_se
)

# Display results

print(
  head(
    genus_results[, c(
      "genus",
      "adjusted_identification",
      "adjusted_se",
      "adjusted_lower_95",
      "adjusted_upper_95"
    )],
    15
  )
)

# Save final genus prediction table

write.csv(
  genus_results,
  file.path(
    output_dir,
    "genus_adjusted_confidence_intervals.csv"
  ),
  row.names = FALSE
)

print("Adjusted genus confidence intervals saved.")

# Extract observed herbarium identification counts

herbarium_observed_data <- data.frame(
  collection = model_frame$collection,
  n_identified = observed_counts[, 1],
  n_unidentified = observed_counts[, 2],
  n_groups = 1
)

# Aggregate counts by herbarium

herbarium_observed <- aggregate(
  cbind(
    n_identified,
    n_unidentified,
    n_groups
  ) ~ collection,
  data = herbarium_observed_data,
  FUN = sum
)

# Calculate total specimen counts

herbarium_observed$total_specimens <-
  herbarium_observed$n_identified +
  herbarium_observed$n_unidentified

# Calculate observed identification proportions

herbarium_observed$observed_identification <-
  herbarium_observed$n_identified /
  herbarium_observed$total_specimens

herbarium_observed$observed_non_identification <-
  1 - herbarium_observed$observed_identification

# Validate counts

stopifnot(
  nrow(herbarium_observed) == 1643,
  sum(herbarium_observed$total_specimens) == 22365251,
  sum(herbarium_observed$n_groups) == 1800206
)

# Save observed herbarium results

write.csv(
  herbarium_observed,
  file.path(output_dir, "herbarium_observed.csv"),
  row.names = FALSE
)

print("Observed herbarium counts successfully validated.")

# Extract herbarium random intercepts and uncertainty

herbarium_re <- ranef(
  model,
  condVar = TRUE
)$cond$collection

herbarium_variance <- attr(
  herbarium_re,
  "condVar"
)

# Validate random-effect dimensions

stopifnot(
  nrow(herbarium_re) == 1643,
  length(herbarium_variance) == 1643
)

herbarium_adjusted <- data.frame(
  collection = rownames(herbarium_re),
  random_intercept = herbarium_re[, "(Intercept)"],
  random_intercept_se = sqrt(
    as.numeric(herbarium_variance)
  )
)

# Calculate approximate conditional uncertainty intervals

herbarium_adjusted$lower_95 <-
  herbarium_adjusted$random_intercept -
  1.96 * herbarium_adjusted$random_intercept_se

herbarium_adjusted$upper_95 <-
  herbarium_adjusted$random_intercept +
  1.96 * herbarium_adjusted$random_intercept_se

# Express herbarium effects as relative odds

herbarium_adjusted$relative_identification_odds <-
  exp(herbarium_adjusted$random_intercept)

# Save herbarium effects

write.csv(
  herbarium_adjusted,
  file.path(output_dir, "herbarium_random_effects.csv"),
  row.names = FALSE
)

print("Herbarium random effects successfully extracted.")

# Construct common reference conditions for herbaria

# Create a lookup of fitted herbarium random intercepts

herbarium_lookup <- setNames(
  herbarium_adjusted$random_intercept,
  herbarium_adjusted$collection
)

# Remove the original herbarium contribution
# Retain genus, year and missing-year effects

herbarium_reference_log_odds <-
  fitted_log_odds -
  herbarium_lookup[
    as.character(model_frame$collection)
  ]

# Validate reference distribution

stopifnot(
  length(herbarium_reference_log_odds) == 1800206,
  all(is.finite(herbarium_reference_log_odds))
)

print("Herbarium reference distribution successfully constructed.")


# Compress identical reference values

reference_frequency <- aggregate(
  list(weight = rep(1, length(herbarium_reference_log_odds))),
  by = list(log_odds = herbarium_reference_log_odds),
  FUN = sum
)

stopifnot(
  sum(reference_frequency$weight) == 1800206
)

# Function to calculate standardised identification

standardise_herbarium <- function(intercept) {
  
  weighted.mean(
    plogis(reference_frequency$log_odds + intercept),
    w = reference_frequency$weight
  )
}

# Calculate adjusted identification probabilities

herbarium_adjusted$adjusted_identification <- vapply(
  herbarium_adjusted$random_intercept,
  standardise_herbarium,
  numeric(1)
)

herbarium_adjusted$adjusted_non_identification <-
  1 - herbarium_adjusted$adjusted_identification

print("Adjusted herbarium probabilities calculated.")

# Calculate approximate conditional uncertainty intervals

herbarium_adjusted$adjusted_lower_95 <- vapply(
  herbarium_adjusted$lower_95,
  standardise_herbarium,
  numeric(1)
)

herbarium_adjusted$adjusted_upper_95 <- vapply(
  herbarium_adjusted$upper_95,
  standardise_herbarium,
  numeric(1)
)

# Convert intervals to non-identification probabilities

herbarium_adjusted$unidentified_lower_95 <-
  1 - herbarium_adjusted$adjusted_upper_95

herbarium_adjusted$unidentified_upper_95 <-
  1 - herbarium_adjusted$adjusted_lower_95

stopifnot(
  all(is.finite(herbarium_adjusted$adjusted_identification)),
  all(
    herbarium_adjusted$adjusted_lower_95 <=
      herbarium_adjusted$adjusted_identification
  ),
  all(
    herbarium_adjusted$adjusted_upper_95 >=
      herbarium_adjusted$adjusted_identification
  )
)

# Combine observed and adjusted herbarium results

herbarium_results <- merge(
  herbarium_observed,
  herbarium_adjusted,
  by = "collection"
)

# Validate combined results

stopifnot(
  nrow(herbarium_results) == 1643,
  sum(herbarium_results$total_specimens) == 22365251
)

# Rank herbaria by adjusted non-identification

herbarium_results$adjusted_rank <- rank(
  -herbarium_results$adjusted_non_identification,
  ties.method = "min"
)

herbarium_results <- herbarium_results[
  order(herbarium_results$adjusted_rank),
]

# Select well-represented herbaria for interpretation

herbarium_results_large <- subset(
  herbarium_results,
  total_specimens >= 1000 & n_groups >= 100
)

# Display selected results

display_columns <- c(
  "collection",
  "total_specimens",
  "n_unidentified",
  "observed_non_identification",
  "adjusted_non_identification",
  "unidentified_lower_95",
  "unidentified_upper_95"
)

print(head(herbarium_results_large[, display_columns], 20))

print(tail(herbarium_results_large[, display_columns], 20))

# Save results for all herbaria

write.csv(
  herbarium_results,
  file.path(output_dir, "herbarium_adjusted_results.csv"),
  row.names = FALSE
)

# Save results for well-represented herbaria

write.csv(
  herbarium_results_large,
  file.path(output_dir, "herbarium_adjusted_large.csv"),
  row.names = FALSE
)

print("Adjusted herbarium results successfully saved.")