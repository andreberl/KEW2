"""Functions to perform logistic regression."""
#enable non-interactive plot backend with pyqt6
import matplotlib
matplotlib.use("QtAgg")
#import libraries
import polars as pl
import matplotlib.pyplot as plt
import joblib
from datetime import datetime
from pathlib import Path
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import classification_report, ConfusionMatrixDisplay
from sklearn.model_selection import train_test_split
from sklearn.compose import ColumnTransformer
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import OneHotEncoder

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

def train_random_forest(
        df: pl.DataFrame,
        feature_cols: list[str],
        outcome_col: str
        ):
    """ Build a random forest model """
    start_time = datetime.now().strftime("%m-%d_%H:%M")
    # Define output path - redefine object name before saving
    object_name = "NA"
    output_path = Path("outputs") / f'{object_name}_{start_time}'

    print(f'Status message: Encoding data {datetime.now().strftime("%H:%M:%S")}')
    data = df.select(feature_cols + [outcome_col]).to_pandas()

    X = data[feature_cols]
    y = data[outcome_col]

    #numeric_cols = X.select_dtypes(include = "number").columns.tolist()
    categorical_cols = X.select_dtypes(exclude = "number").columns.tolist()

    preprocess = ColumnTransformer([
        ("categorical", make_pipeline(
            OneHotEncoder(handle_unknown= "ignore",
                          sparse_output=True)),
            categorical_cols),
        ],
        remainder = "passthrough"
        )

    #print(df.select(pl.col("Ctrl_countryCode").n_unique()))
    
    #Check numeric data
    for col in feature_cols:
        print(col, df[col].dtype)
        if df[col].dtype.is_numeric():
            print(
                df.select(
                    pl.col(col).is_infinite().sum().alias("infinite"),
                    pl.col(col).is_nan().sum().alias("nan"),
                    pl.col(col).max().alias("max"),
                    pl.col(col).min().alias("min")
                )
            )

    model = make_pipeline(
        preprocess,
        RandomForestClassifier(
            n_estimators= 300,
            random_state= 35,
            class_weight="balanced",
            n_jobs=-1
        )
    )
    #Split train/test data
    X_train, X_test, y_train, y_test = train_test_split(
        X,
        y,
        test_size = 0.2,
        random_state= 35,
        stratify = y
    )
    #Fit the model
    model.fit(X_train, y_train)
    print(f'Status message: Fitting model {datetime.now().strftime("%H:%M:%S")}')
    #Test the model's output
    print(f'Status message: Generating Prediction {datetime.now().strftime("%H:%M:%S")}')
    predictions = model.predict(X_test)
    #Print Results
    results = {
        "report": classification_report(y_test, predictions),
    }

    #Save model
    output_path = Path("outputs") / f'randfor_model_{start_time}'
    joblib.dump(model, output_path)
    # call upon the model with: model = joblib.load("filepath")

    #Generate Confusion Matrix
    ConfusionMatrixDisplay.from_predictions(
        y_test,
        predictions,
        display_labels=["Not Identified (0)", "Identified (1)"],
        cmap="Greens",
        values_format="d"
    )
    plt.title("Random forest: test set")
    plt.tight_layout()
    #save and show confusion matrix
    output_path = Path("outputs") / f'confusion_matrix_{start_time}'
    plt.savefig(output_path, dpi = 300, bbox_inches = "tight")
    plt.show()

    return model, results

