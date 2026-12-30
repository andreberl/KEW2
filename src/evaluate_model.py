""" Evaluate pickle files """

from funcs.randforfuncs import load_pickle, visualize_pickle
from pathlib import Path
from funcs.datamanfuncs import load_outputs_path

forest_path = load_outputs_path("random_forests")

# Define pickle of interest:
model_number = "12-18_15:12" #enter the MM-DD_HH:MM of model here
poi = f"randfor_model_{model_number}"
con_mtx = f"confusion_matrix_{model_number}.png"

metadata, importances = load_pickle(forest_path, poi)

print(metadata)
print(importances.head(10))

visualize_pickle(metadata, importances)