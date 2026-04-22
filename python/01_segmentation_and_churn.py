"""
Customer segmentation (K-Means on RFM) and churn prediction (logistic regression).
Exports model outputs and visualisations for Tableau and docs/.
"""

import os
import warnings
import numpy as np
import pandas as pd
import matplotlib.pyplot as plt
import seaborn as sns
from sqlalchemy import create_engine
from sklearn.preprocessing import StandardScaler
from sklearn.cluster import KMeans
from sklearn.linear_model import LogisticRegression
from sklearn.model_selection import train_test_split, StratifiedKFold, cross_val_score
from sklearn.metrics import (classification_report, confusion_matrix,
                             roc_auc_score, roc_curve, AvgPrecisionScore)
from sklearn.pipeline import Pipeline

warnings.filterwarnings("ignore")

DB_URL = os.getenv("DATABASE_URL", "postgresql://localhost/ecommerce")
OUT_DIR = os.path.join(os.path.dirname(__file__), "..", "tableau-exports")
DOCS_DIR = os.path.join(os.path.dirname(__file__), "..", "docs")
os.makedirs(OUT_DIR, exist_ok=True)
os.makedirs(DOCS_DIR, exist_ok=True)

CHURN_DAYS = 180   # customer is "churned" if no order in 180 days


# ── Data loading ──────────────────────────────────────────────────────────────

def load_rfm(engine) -> pd.DataFrame:
    return pd.read_sql("SELECT * FROM vw_rfm", engine)


def load_clv(engine) -> pd.DataFrame:
    return pd.read_sql("SELECT * FROM vw_clv", engine)


# ── K-Means customer segmentation on RFM ─────────────────────────────────────

def kmeans_segmentation(rfm: pd.DataFrame, n_clusters: int = 5) -> pd.DataFrame:
    features = rfm[["recency_days", "frequency", "monetary"]].copy()

    # Log-transform monetary to reduce skew
    features["monetary"] = np.log1p(features["monetary"])

    scaler = StandardScaler()
    X = scaler.fit_transform(features)

    # Elbow method — determine optimal k
    inertias = {}
    for k in range(2, 11):
        km = KMeans(n_clusters=k, random_state=42, n_init=10)
        km.fit(X)
        inertias[k] = km.inertia_

    # Fit final model
    km = KMeans(n_clusters=n_clusters, random_state=42, n_init=10)
    rfm["cluster"] = km.fit_predict(X)

    # Label clusters by mean RFM rank
    cluster_summary = (
        rfm.groupby("cluster")[["recency_days", "frequency", "monetary"]]
        .mean()
        .assign(label=lambda d: pd.cut(
            d["monetary"].rank(), bins=n_clusters,
            labels=["Low Value", "Below Average", "Average", "High Value", "Champions"]
        ))
    )

    rfm["cluster_label"] = rfm["cluster"].map(cluster_summary["label"])

    # Elbow plot
    fig, ax = plt.subplots(figsize=(8, 4))
    ax.plot(list(inertias.keys()), list(inertias.values()), marker="o", color="#1565C0")
    ax.axvline(n_clusters, color="red", linestyle="--", label=f"Selected k={n_clusters}")
    ax.set_xlabel("Number of Clusters (k)")
    ax.set_ylabel("Inertia")
    ax.set_title("K-Means Elbow Method")
    ax.legend()
    plt.tight_layout()
    fig.savefig(os.path.join(DOCS_DIR, "kmeans_elbow.png"), dpi=150)
    plt.close()

    # Cluster profile
    profile = (
        rfm.groupby("cluster_label")[["recency_days", "frequency", "monetary"]]
        .agg(["mean", "count"])
    )
    profile.columns = ["_".join(c) for c in profile.columns]
    profile.to_csv(os.path.join(OUT_DIR, "cluster_profiles.csv"))

    rfm[["customer_unique_id", "recency_days", "frequency", "monetary",
         "rfm_segment", "cluster", "cluster_label"]].to_csv(
        os.path.join(OUT_DIR, "customer_segments.csv"), index=False
    )
    print(f"Segmentation complete: {rfm['cluster_label'].value_counts().to_dict()}")
    return rfm


# ── Churn prediction ──────────────────────────────────────────────────────────

def build_churn_features(clv: pd.DataFrame) -> pd.DataFrame:
    snapshot = pd.Timestamp.today()
    df = clv.copy()
    df["last_order_date"] = pd.to_datetime(df["last_order_date"])
    df["days_since_last"] = (snapshot - df["last_order_date"]).dt.days
    df["churned"] = (df["days_since_last"] > CHURN_DAYS).astype(int)

    features = [
        "total_orders", "total_revenue", "avg_order_value",
        "purchase_freq_annual", "clv_12m_est"
    ]
    df = df.dropna(subset=features + ["churned"])
    return df, features


def train_churn_model(clv: pd.DataFrame):
    df, features = build_churn_features(clv)

    X = df[features]
    y = df["churned"]

    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=0.2, random_state=42, stratify=y
    )

    pipe = Pipeline([
        ("scaler", StandardScaler()),
        ("model", LogisticRegression(class_weight="balanced", max_iter=500, random_state=42))
    ])

    # Cross-validated AUC
    cv = StratifiedKFold(n_splits=5, shuffle=True, random_state=42)
    cv_auc = cross_val_score(pipe, X_train, y_train, cv=cv, scoring="roc_auc")
    print(f"CV ROC-AUC: {cv_auc.mean():.4f} ± {cv_auc.std():.4f}")

    pipe.fit(X_train, y_train)
    y_pred = pipe.predict(X_test)
    y_prob = pipe.predict_proba(X_test)[:, 1]

    print(classification_report(y_test, y_pred, target_names=["Active", "Churned"]))

    # ROC curve
    fpr, tpr, _ = roc_curve(y_test, y_prob)
    auc = roc_auc_score(y_test, y_prob)

    fig, axes = plt.subplots(1, 2, figsize=(14, 5))

    axes[0].plot(fpr, tpr, color="#1565C0", lw=2, label=f"ROC AUC = {auc:.4f}")
    axes[0].plot([0, 1], [0, 1], "k--", lw=1)
    axes[0].set_xlabel("False Positive Rate")
    axes[0].set_ylabel("True Positive Rate")
    axes[0].set_title("Churn Model — ROC Curve")
    axes[0].legend()

    # Confusion matrix
    cm = confusion_matrix(y_test, y_pred)
    sns.heatmap(cm, annot=True, fmt="d", cmap="Blues", ax=axes[1],
                xticklabels=["Predicted Active", "Predicted Churned"],
                yticklabels=["Actual Active", "Actual Churned"])
    axes[1].set_title("Confusion Matrix")

    plt.tight_layout()
    fig.savefig(os.path.join(DOCS_DIR, "churn_model_evaluation.png"), dpi=150)
    plt.close()

    # Feature importance (coefficients)
    coefs = pd.DataFrame({
        "feature": features,
        "coefficient": pipe.named_steps["model"].coef_[0]
    }).sort_values("coefficient", ascending=False)
    coefs.to_csv(os.path.join(OUT_DIR, "churn_feature_importance.csv"), index=False)

    # Export predictions
    df["churn_probability"] = pipe.predict_proba(X)[:, 1]
    df["churn_risk_tier"] = pd.cut(
        df["churn_probability"],
        bins=[0, 0.33, 0.66, 1.0],
        labels=["Low Risk", "Medium Risk", "High Risk"]
    )
    df[["customer_unique_id", "churned", "churn_probability", "churn_risk_tier"]].to_csv(
        os.path.join(OUT_DIR, "churn_predictions.csv"), index=False
    )
    print(f"Churn predictions saved. Test AUC: {auc:.4f}")
    return pipe


# ── Main ──────────────────────────────────────────────────────────────────────

if __name__ == "__main__":
    engine = create_engine(DB_URL)

    rfm = load_rfm(engine)
    print(f"RFM: {len(rfm)} customers")
    rfm = kmeans_segmentation(rfm)

    clv = load_clv(engine)
    print(f"CLV: {len(clv)} customers")
    train_churn_model(clv)

    print("\nAll outputs written to tableau-exports/ and docs/")
