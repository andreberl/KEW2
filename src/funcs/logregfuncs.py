"""Functions to perform logistic regression."""

import csv
import sys
import polars as pl
from pathlib import Path

def combine_data(ident: Path, unident: Path):
    """
    Combine data and add binary identifier.
    True for Identified
    False for Unidentified
    In "identified" column.
    """
    # Convert to df and add "Identified" column
    df_ident = pl.read_csv(ident)
    df_ident = df_ident(
        pl.lit("True").alias("Identified")
    )

    df_unident = pl.read_csv(unident)
    df_unident = df_unident(
        pl.lit("False").alias("Identified")
    )

    #Combine df's
    df = pl.concat([df_ident, df_unident])

    return df