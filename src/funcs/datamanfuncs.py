"""Data Manipulation Functions."""

import csv
import sys
import polars as pl
from collections import Counter
from pathlib import Path


def load_data_path(filename: str):
    """
    Return string of datapath for given filename in 'data' 
    folder one step above project dir
    """
    project_root = Path(__file__).resolve().parents[3]
    return project_root / "data" / filename

def load_outputs_path(filename: str):
    """
    Return the str path of the outputs folder and given filename
    from funcs folder
    """
    src_path = Path(__file__).resolve().parents[1]
    return src_path / "outputs" / filename

def count_unique_genera(data_path: str | Path):
    """
    Return a table that lists the unique Family - Genera combination and the total 
    occurances in the table.
    """
    csv.field_size_limit(sys.maxsize)

    counts = Counter()
    with Path(data_path).open("r", encoding="utf-8-sig", newline="") as file:
        reader = csv.DictReader(file)

        for row in reader:
            family = (row.get("Ctrl_family")).strip()
            genus = (row.get("genus")).strip()

            if family and genus:
                counts[(family, genus)] += 1

    return[
        {"Family": family, "Genus": genus, "Count": count}
        for (family, genus), count in sorted (counts.items())
    ]

def save_genus_counts(data: str | Path, ouput_path: str):
    """Create a csv file for the genus counts."""
    with open(ouput_path, "w", newline="", encoding="utf-8") as file:
        writer = csv.writer(file)
        writer.writerow(["Family", "Genus", "Count"])

        for row in data:
            writer.writerow([row["Family"], row["Genus"], row["Count"]])
    
    return

def extract_column_count(data: str | Path, column_name: str):
    """
    Create df for total number of "Total_Registrations" given by column_name
    """
    df = (
        pl.scan_csv(
            data, 
            schema_overrides={column_name: pl.String},
            )
        .select(column_name)
        .group_by(column_name)
        .len(name="Total_Registrations")
        .sort(column_name)
        .collect()
    )
    return df

def unidentified_percentage(
        data_ident: pl.DataFrame, 
        data_unident: pl.DataFrame, 
        on_column: str, 
        data_column: str, 
        output_path: str | Path
        ):
    """ 
    Compare two values of dataframe for percentage. 
    data_indent and data_unident should be polars dataframes
    on_column and data_column should be string values of columns in the given dataframe where
    data_column is named the same in both columns
    """
    calc_column = "Unidentified_Percentage"
    # Join columns and calculate the percentage
    right_column = f"{data_column}_right"
    df = (data_ident.join(
        data_unident,
        on = on_column,
        how = "full",
        coalesce = True
        )
    .with_columns(
            pl.col(data_column).fill_null(0),
            pl.col(right_column).fill_null(0)
        )
    .with_columns(
        pl.when(
            (pl.col(data_column) + pl.col(right_column)) > 0
        )
        .then(
            pl.col(right_column) / 
            (pl.col(data_column) + pl.col(right_column)) * 100
        )
        .otherwise(None)
        .alias(calc_column)
        )
    .sort(on_column)
    )
    # Rename columns to specify orgin
    df = df.rename({
        data_column : "Registrations_Ident",
        right_column : "Registrations_Unident"
    })
    df.write_csv(output_path)
    print(f"Unidentified Percentage calculated for {on_column} and saved under {output_path}")
    return df, calc_column

def decade_count(
        df: pl.DataFrame,
        output_path: str | Path,
        on_column: str = "Ctrl_year"
):
    df_decade =( df.with_columns(
                (
                    pl.col(on_column)
                    .cast(pl.Int64, strict = False)
                    // 10 * 10
                ).alias("Decade")
            )
        .filter(pl.col("Decade").is_not_null())
                .group_by("Decade")
        .agg(
            pl.col("Registrations_Ident").sum(),
            pl.col("Registrations_Unident").sum()
        )
        .with_columns(
            (
                pl.col("Registrations_Ident")
                + pl.col("Registrations_Unident")
            ).alias("Total")
        )
        .with_columns(
            pl.when(pl.col("Total") > 0)
            .then(
                pl.col("Registrations_Unident")
                / pl.col("Total") * 100
            )
            .otherwise(None)
            .alias("Unidentified_Percentage")
        )
        .drop("Total")
        .sort("Decade")
    )
    df_decade.write_csv(output_path)
    return df_decade

def combine_data(ident: Path, unident: Path):
    """
    Combine data and add binary identifier.
    1 for Identified
    0 for Unidentified
    In "identified" column.
    """
    # Convert to df and add "Identified" column
    df_ident = pl.read_csv(
        ident,
        schema_overrides={
            "Ctrl_gbifID": pl.String, 
            "Ctrl_year": pl.Int64, 
            "parseGBIF_decimalLatitude": pl.Float64,
            "parseGBIF_decimalLongitude": pl.Float64
            }
        )
    df_ident = df_ident.with_columns(
        pl.lit("1").alias("identified")
    )

    df_unident = pl.read_csv(
        unident,
        schema_overrides={
            "Ctrl_gbifID": pl.String, 
            "Ctrl_year": pl.Int64, 
            "parseGBIF_decimalLatitude": pl.Float64,
            "parseGBIF_decimalLongitude": pl.Float64
            }
        )
    df_unident = df_unident.with_columns(
        pl.lit("0").alias("identified")
    )

    #Combine df's
    df = pl.concat([df_ident, df_unident])

    return df

def df_sample_set(df: pl.DataFrame, size: int):
    """ Pull a sample set of given size """
    sample = df.sample(n = size, seed = 35)
    return sample

def fill_nulls(df: pl.DataFrame, column_name: str, fill_value):
    """ Fill missing values with fill_value and add column {column_name}_missing"""
    df_filled = df.with_columns(
        pl.col(column_name).is_null().cast(pl.Int8).alias(f"{column_name}_missing"),
        pl.col(column_name).fill_null(fill_value)
    )
    return df_filled

def add_by_genus(main_data: pl.DataFrame, by_genus_data: Path, sup_column: str):
    """
    Join data by genus to a df. 'on_column' represents the column name of the 
    data of interest for string data.
    """
    df = main_data
    # Read the supplementary file
    df_supp = (
        pl.read_csv(by_genus_data,
                    schema_overrides={
                        "genus": pl.String,
                        sup_column: pl.String,
                    })
                    .select(["genus", sup_column])
    )

    df_supp_capped = df_supp.with_columns(
        pl.col("genus").cast(pl.String).str.strip_chars().str.to_uppercase()
    )
    # Combine data into a single df adding the on_column as a new column
    result = (
        df.join(df_supp_capped, on="genus", how="left")
    )
    # Return combined df
    return result