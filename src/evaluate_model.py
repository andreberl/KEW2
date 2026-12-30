""" Evaluate pickle files """

from funcs.randforfuncs import load_pickle, visualize_pickle
from pathlib import Path
from funcs.datamanfuncs import load_outputs_path

rfoutputs_path = load_outputs_path("random_forests")

# Define pickle of interest:
model_number = "12-30_19:44" #enter the MM-DD_HH:MM of model here
poi = f"randfor_model_{model_number}"
con_mtx = f"confusion_matrix_{model_number}.png"
poi_folder = f'rf_{model_number}'
forest_folder = rfoutputs_path / poi_folder

metadata, importances = load_pickle(forest_folder, poi)

print(metadata)
print(importances.head(10))

visualize_pickle(metadata, importances)