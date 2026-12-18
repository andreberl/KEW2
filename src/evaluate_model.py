""" Evaluate pickle files """

from funcs.randforfuncs import load_pickle
from pathlib import Path
from funcs.datamanfuncs import load_outputs_path

forest_path = load_outputs_path("random_forests")

# Define pickle of interest
poi = "randfor_model_12-15_14:16"

load_pickle(f"{forest_path}/{poi}")


