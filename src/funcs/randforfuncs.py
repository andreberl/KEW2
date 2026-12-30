"""Functions to perform logistic regression."""
#enable non-interactive plot backend with pyqt6
import matplotlib
matplotlib.use("QtAgg")
#import libraries
import os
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
import pickle
import json

def train_random_forest(
        df: pl.DataFrame,
        feature_cols: list[str],
        outcome_col: str
        ):
    """ Build a random forest model """
    start_time = datetime.now().strftime("%m-%d_%H:%M")
    # Make a new folder for the model:
    randfor_folder = Path("outputs") / "random_forests" / f'rf_{start_time}'
    os.makedirs(randfor_folder, exist_ok=True)
    # Define output path - redefine object name before saving
    object_name = "NA"
    output_path = randfor_folder / f'{object_name}_{start_time}'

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
            n_estimators= 100,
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
    model_name = f'randfor_model_{start_time}'
    output_path = randfor_folder / model_name
    joblib.dump(model, output_path)
    # call upon the model with: model = joblib.load("filepath")
   
    #Save model metadata
    metadata = {
        "model_name": model_name,
        "dataset_rows": len(data),
        "training_rows": len(X_train),
        "test_rows": len(X_test),
        "n_estimators": model.named_steps["randomforestclassifier"].n_estimators,
        "features": feature_cols
    }
    with open(f"{output_path}_metadata.json", "w") as f:
        json.dump(metadata, f, indent=2)
    print(f"Model saved as {model_name}")
    print("Meta-data for model is:")
    print(metadata)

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
    #save and close confusion matrix
    output_path = randfor_folder / f'confusion_matrix_{start_time}'
    plt.savefig(output_path, dpi = 300, bbox_inches = "tight")
    plt.close()

    return model, results, randfor_folder

def load_pickle(
        pickle_path: str,
        poi: str
):
    """
    Loads Pickle data of a model including 
    metadata and importances
    """
    with open(f"{pickle_path}/{poi}_metadata.json", "r") as m:
        metadata = json.load(m)

    with open(f"{pickle_path}/{poi}", "rb") as f:
        obj = joblib.load(f)

    #Pull importances into a df
    preprocessor = obj.named_steps["columntransformer"]
    forest = obj.named_steps["randomforestclassifier"]

    feature_names = preprocessor.get_feature_names_out()
    importances = forest.feature_importances_

    importance_df = pl.DataFrame({
        "feature": feature_names,
        "importance": importances,
    }).sort("importance", descending = True)

    return metadata, importance_df

def visualize_pickle(
        metadata: str,
        importances: pl.DataFrame     
):
    """Loads the top ten importance variables and plots
    the importance
    """
    data = importances
    data_topten = (
        data
        .sort("importance", descending=True)
        .head(10)
    )
    model_name = metadata["model_name"]
    model_ver = model_name[len("randfor_modle_"):]
    output_path = Path("outputs") / "random_forests" / f'rf_{model_ver}' / f'10feature_importances_{model_name}.png'
    #Reverse horizontal bar chart so most significant is at the top
    plot_data = data_topten.reverse()

    fig, ax = plt.subplots(figsize=(9,6))
    ax.barh(
        plot_data["feature"].to_list(),
        plot_data["importance"].to_list(),
        color = "steelblue"
    )
    ax.set_xlabel = ("Importance")
    ax.set_title("Top 10 Random Forest Feature Importances")
    fig.tight_layout()
    fig.savefig(output_path, dpi=200, bbox_inches="tight")
    plt.close(fig)

    return