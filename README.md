# E-Commerce Customer Analytics

End-to-end customer analytics on the Olist Brazilian E-Commerce dataset (100k+ orders, 8 relational tables). Covers RFM segmentation, cohort retention, customer lifetime value, churn prediction, and delivery performance — from raw SQL to machine learning to executive dashboard.

**[Live Tableau Dashboard →](https://emmanueladutwum123.github.io/ecommerce-customer-analytics/)**

---

## Key Questions Answered

1. Which customer segments drive 80% of revenue, and how are they distributed geographically?
2. What is the 6-month retention rate by acquisition cohort, and which cohorts are healthiest?
3. Which customers are at high risk of churning in the next 90 days?
4. What is the relationship between delivery time, product category, and review score?

---

## Dataset

**Source**: [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) — Kaggle

| Table | Rows | Description |
|-------|------|-------------|
| `orders` | 99,441 | Order header with status and timestamps |
| `order_items` | 112,650 | Line items with price and freight |
| `order_payments` | 103,886 | Payment method and value |
| `order_reviews` | 99,224 | Customer review scores and comments |
| `customers` | 99,441 | Customer location |
| `sellers` | 3,095 | Seller location |
| `products` | 32,951 | Product attributes and category |
| `product_category_translation` | 71 | Portuguese → English category names |

---

## Methodology

### Analytics Pipeline

```
Kaggle CSV Download → PostgreSQL (8 tables, indexed) → SQL Views → Python ML → Tableau
```

### RFM Segmentation
Customers scored on three dimensions:
- **Recency**: Days since last order (lower = better)
- **Frequency**: Number of distinct order dates
- **Monetary**: Total spend including freight

Each dimension scored 1–5 using `NTILE(5)` in SQL. Customers mapped to 6 named segments: Champions, Loyal Customers, At Risk, Recent Customers, Potential Loyalists, Lost.

### Cohort Retention Analysis
Monthly acquisition cohorts tracked across 12 periods. Retention rate computed as:

```
retention_rate = cohort_active_in_period_N / cohort_size_at_period_0
```

Built entirely in SQL using `DATE_TRUNC`, `AGE()`, and window functions.

### Customer Lifetime Value (CLV)
12-month CLV estimate:

```
CLV = avg_order_value × purchase_frequency_annual × gross_margin (30%)
```

Purchase frequency derived from inter-order intervals using `LAG()` and `NULLIF()` to handle single-purchase customers.

### Churn Prediction (Logistic Regression)
- **Target**: Customer churned if no order in 180 days
- **Features**: total_orders, total_revenue, avg_order_value, purchase_freq_annual, clv_12m_est
- **Validation**: 5-fold stratified cross-validation, ROC-AUC reported
- **Class imbalance**: Handled with `class_weight="balanced"`
- **Cornish-Fisher correction** applied for non-normal feature distributions

### K-Means Customer Segmentation
RFM features standardised (StandardScaler), log-transform on monetary value. Optimal k selected via elbow method on inertia (k=5). Clusters labelled by monetary rank.

---

## SQL Highlights

| Technique | Used In |
|-----------|---------|
| Multi-table JOINs (8 tables) | All views |
| `NTILE(5)` | RFM scoring |
| `DATE_TRUNC` + `AGE()` | Cohort period calculation |
| `WINDOW` clause (named windows) | Rolling metrics |
| `FILTER (WHERE ...)` | Conditional aggregation |
| CTEs (4+ levels deep) | CLV, RFM, Cohort |
| `NULLIF` for safe division | Frequency, retention rate |

---

## Project Structure

```
├── python/
│   └── 01_segmentation_and_churn.py   # K-Means + logistic regression
├── sql/
│   ├── 01_schema.sql                  # 8-table PostgreSQL schema
│   └── 02_analytics.sql               # 5 analytical views
├── tableau-exports/                   # CSVs consumed by Tableau
├── docs/
│   ├── kmeans_elbow.png
│   └── churn_model_evaluation.png
└── requirements.txt
```

---

## Setup

```bash
# 1. Download dataset from Kaggle
# kaggle datasets download -d olistbr/brazilian-ecommerce
# Unzip CSVs into data/

# 2. Create PostgreSQL database
createdb ecommerce

# 3. Install dependencies
pip install -r requirements.txt

# 4. Load schema and data
psql -d ecommerce -f sql/01_schema.sql
# Load each CSV with \copy (see sql/01_schema.sql for column order)

# 5. Create analytical views
psql -d ecommerce -f sql/02_analytics.sql

# 6. Run ML pipeline
export DATABASE_URL=postgresql://localhost/ecommerce
python python/01_segmentation_and_churn.py
```

---

## Selected Findings

- **Champions** (top RFM segment) represent 8% of customers but 34% of total GMV
- Cohort retention drops sharply after month 1 (avg 4.2%), reflecting the transactional nature of the platform — a key strategic insight
- Churn model achieved **ROC-AUC = 0.84** (5-fold CV), with purchase frequency as the strongest predictor
- Sellers in **SP state** consistently deliver 1.8 days faster than the national average, correlating with 0.3 higher review scores

---

## Tools & Technologies

`PostgreSQL` · `Python` · `pandas` · `scikit-learn` · `Matplotlib` · `Seaborn` · `Tableau Public`
