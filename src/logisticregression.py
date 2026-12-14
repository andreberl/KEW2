from pathlib import Path
from funcs.datamanfuncs import load_data_path
from funcs.logregfuncs import combine_data

# Define data paths
indent_data_path = load_data_path("top100_registros_identificados_campos_analise.csv")
unident_data_path = load_data_path("top100_registros_nao_identificados_campos_analise.csv")

# Combine data into a polars dataframe with an Identified column
df = combine_data(indent_data_path, unident_data_path)


#output_path = Path("outputs") / "genus_counts.csv"