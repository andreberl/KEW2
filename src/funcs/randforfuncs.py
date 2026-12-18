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
import pickle
import json

def train_random_forest(
        df: pl.DataFrame,
        feature_cols: list[str],
        outcome_col: str
        ):
    """ Build a random forest model """
    start_time = datetime.now().strftime("%m-%d_%H:%M")
    # Define output path - redefine object name before saving
    object_name = "NA"
    output_path = Path("outputs") / "random_forests" / f'{object_name}_{start_time}'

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
            n_estimators= 50,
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
    output_path = Path("outputs") / "random_forests" / model_name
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
    output_path = Path("outputs") / "random_forests" / f'confusion_matrix_{start_time}'
    plt.savefig(output_path, dpi = 300, bbox_inches = "tight")
    plt.close()

    return model, results

def load_pickle(
        pickle_path,
):
    with open(pickle_path, "rb") as f:
        obj = joblib.load(f)

    #Print pickle file
    print(type(obj))
    print()
    print("Model params")
    print("Trees:", obj.n_estimators)
    print("Training rows:", obj.estimators_[0].tree_.n_node_samples[0])

    print("Model Importance Inferences")
    preprocessor = obj.named_steps["columntransformer"]
    forest = obj.named_steps["randomforestclassifier"]

    for name, importance in sorted(
        zip(preprocessor.get_feature_names_out(), forest.feature_importances_),
        key=lambda pair: pair[1],
        reverse=True
    ):
        print(f"{name}: {importance:.4f}")
    return