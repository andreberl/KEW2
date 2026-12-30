""" Generate a random forest """

from pathlib import Path
import polars as pl
from funcs.datamanfuncs import load_data_path, add_by_genus, combine_data, df_sample_set, fill_nulls
from funcs.randforfuncs import train_random_forest

# Define data paths
indent_data_path = load_data_path("top100_registros_identificados_campos_analise.csv")
unident_data_path = load_data_path("top100_registros_nao_identificados_campos_analise.csv")

# Combine data into a polars dataframe with an Identified column
df = combine_data(indent_data_path, unident_data_path)
# Add supplemental data:
sup_gf = load_data_path("dataset_with_growth_forms.csv") #growth form data
df = add_by_genus(df, sup_gf, "Growth_form")
sup_pub = load_data_path("dataset_with_publications.csv") #publication data
df = add_by_genus(df, sup_pub, "Publication_count")

# to be deleted
#pl.Config.set_tbl_cols(-1)
#print(df.head(10))
# pl.Config.restore_defaults()

df_sample = df_sample_set(df,100000) #sample of data
#df_sample = df #all data

df_sample = fill_nulls(df_sample, "Ctrl_year", 0)
df_sample = fill_nulls(df_sample, "Ctrl_countryCode", "Not_Specified")
df_sample = fill_nulls(df_sample, "Ctrl_collectionCodeStandalize", "Not_Specified")
df_sample = fill_nulls(df_sample, "Publication_count", 0)

model, results, result_path = train_random_forest(
    df = df_sample,
    feature_cols= [
        "Ctrl_year",
        "Ctrl_year_missing",
        "Ctrl_countryCode",
        "Ctrl_countryCode_missing",
        "Ctrl_family",
        "genus",
        "Ctrl_collectionCodeStandalize",
        "Ctrl_collectionCodeStandalize_missing",
        "Growth_form",
        "Publication_count",
        "Publication_count_missing"
    ],
    outcome_col= "identified"
)
print(result_path)
print(results["report"])
