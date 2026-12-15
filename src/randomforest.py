from pathlib import Path
import polars as pl
from funcs.datamanfuncs import load_data_path
from funcs.randforfuncs import combine_data, train_random_forest, df_sample_set, fill_nulls

# Define data paths
indent_data_path = load_data_path("top100_registros_identificados_campos_analise.csv")
unident_data_path = load_data_path("top100_registros_nao_identificados_campos_analise.csv")

# Combine data into a polars dataframe with an Identified column
df = combine_data(indent_data_path, unident_data_path)
# Add supplemental data:


# make sample data - or switch off by hashing and unhashing
df_sample = df_sample_set(df,100000)
#df_sample = df

df_sample = fill_nulls(df_sample, "Ctrl_year", 0)
df_sample = fill_nulls(df_sample, "Ctrl_countryCode", "Not_Specified")

model, results = train_random_forest(
    df = df_sample,
    feature_cols= [
        "Ctrl_year",
        "Ctrl_year_missing",
        "Ctrl_countryCode",
        "Ctrl_countryCode_missing",
        "Ctrl_family",
        "genus",
        "Ctrl_collectionCodeStandalize"
    ],
    outcome_col= "identified"
)
print(results["report"])
