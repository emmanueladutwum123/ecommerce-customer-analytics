-- ============================================================
-- Advanced analytics queries — all export-ready for Tableau
-- ============================================================


-- ── 1. RFM Scoring (Recency, Frequency, Monetary) ───────────────────────────
CREATE OR REPLACE VIEW vw_rfm AS
WITH snapshot_date AS (
    SELECT MAX(order_purchase_timestamp)::DATE AS snap FROM orders
),
customer_orders AS (
    SELECT
        c.customer_unique_id,
        o.order_purchase_timestamp::DATE                          AS order_date,
        COALESCE(SUM(oi.price + oi.freight_value), 0)            AS order_value
    FROM orders o
    JOIN customers c         USING (customer_id)
    JOIN order_items oi      USING (order_id)
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id, o.order_purchase_timestamp::DATE
),
rfm_raw AS (
    SELECT
        customer_unique_id,
        (SELECT snap FROM snapshot_date) - MAX(order_date)       AS recency_days,
        COUNT(DISTINCT order_date)                               AS frequency,
        SUM(order_value)                                         AS monetary
    FROM customer_orders
    GROUP BY customer_unique_id
),
rfm_scored AS (
    SELECT *,
        NTILE(5) OVER (ORDER BY recency_days DESC)  AS r_score,  -- lower days = better
        NTILE(5) OVER (ORDER BY frequency)          AS f_score,
        NTILE(5) OVER (ORDER BY monetary)           AS m_score
    FROM rfm_raw
)
SELECT *,
    CONCAT(r_score, f_score, m_score)                           AS rfm_cell,
    ROUND((r_score + f_score + m_score) / 3.0, 2)              AS rfm_avg,
    CASE
        WHEN r_score >= 4 AND f_score >= 4 AND m_score >= 4    THEN 'Champions'
        WHEN r_score >= 3 AND f_score >= 3                     THEN 'Loyal Customers'
        WHEN r_score >= 4 AND f_score <= 2                     THEN 'Recent Customers'
        WHEN f_score >= 3 AND r_score <= 2                     THEN 'At Risk'
        WHEN r_score <= 2 AND f_score <= 2 AND m_score <= 2    THEN 'Lost'
        ELSE                                                        'Potential Loyalists'
    END                                                         AS rfm_segment
FROM rfm_scored;


-- ── 2. Monthly Cohort Retention ──────────────────────────────────────────────
CREATE OR REPLACE VIEW vw_cohort_retention AS
WITH first_order AS (
    SELECT
        c.customer_unique_id,
        DATE_TRUNC('month', MIN(o.order_purchase_timestamp))::DATE AS cohort_month
    FROM orders o
    JOIN customers c USING (customer_id)
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
),
order_periods AS (
    SELECT
        c.customer_unique_id,
        DATE_TRUNC('month', o.order_purchase_timestamp)::DATE      AS order_month
    FROM orders o
    JOIN customers c USING (customer_id)
    WHERE o.order_status = 'delivered'
),
cohort_data AS (
    SELECT
        f.cohort_month,
        op.order_month,
        EXTRACT(YEAR FROM AGE(op.order_month, f.cohort_month)) * 12 +
        EXTRACT(MONTH FROM AGE(op.order_month, f.cohort_month))    AS period_number,
        COUNT(DISTINCT f.customer_unique_id)                        AS active_customers
    FROM first_order f
    JOIN order_periods op USING (customer_unique_id)
    GROUP BY f.cohort_month, op.order_month
),
cohort_sizes AS (
    SELECT cohort_month, active_customers AS cohort_size
    FROM cohort_data WHERE period_number = 0
)
SELECT
    cd.cohort_month,
    cd.period_number,
    cd.active_customers,
    cs.cohort_size,
    ROUND(cd.active_customers::NUMERIC / cs.cohort_size * 100, 2) AS retention_rate_pct
FROM cohort_data cd
JOIN cohort_sizes cs USING (cohort_month)
ORDER BY cohort_month, period_number;


-- ── 3. Customer Lifetime Value (12-month predicted CLV) ─────────────────────
CREATE OR REPLACE VIEW vw_clv AS
WITH customer_stats AS (
    SELECT
        c.customer_unique_id,
        COUNT(DISTINCT o.order_id)                                  AS total_orders,
        SUM(oi.price + oi.freight_value)                            AS total_revenue,
        AVG(oi.price + oi.freight_value)                            AS avg_order_value,
        MIN(o.order_purchase_timestamp)::DATE                       AS first_order_date,
        MAX(o.order_purchase_timestamp)::DATE                       AS last_order_date,
        (MAX(o.order_purchase_timestamp) - MIN(o.order_purchase_timestamp)) /
            NULLIF(COUNT(DISTINCT o.order_id) - 1, 0)              AS avg_days_between_orders
    FROM orders o
    JOIN customers c    USING (customer_id)
    JOIN order_items oi USING (order_id)
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
)
SELECT *,
    -- Purchase frequency per year
    CASE WHEN avg_days_between_orders > 0
        THEN 365.0 / avg_days_between_orders
        ELSE 1
    END                                                             AS purchase_freq_annual,
    -- Simple 12-month CLV estimate: avg_order_value × purchase_freq × gross_margin
    avg_order_value
        * CASE WHEN avg_days_between_orders > 0
               THEN 365.0 / avg_days_between_orders ELSE 1 END
        * 0.30                                                      AS clv_12m_est   -- 30% assumed margin
FROM customer_stats;


-- ── 4. Delivery performance & NPS proxy ─────────────────────────────────────
CREATE OR REPLACE VIEW vw_delivery_performance AS
SELECT
    s.seller_state,
    c.customer_state,
    pct.product_category_name_english                              AS category,
    COUNT(o.order_id)                                              AS total_orders,
    AVG(EXTRACT(EPOCH FROM (o.order_delivered_customer - o.order_purchase_timestamp)) / 86400)
                                                                   AS avg_delivery_days,
    AVG(EXTRACT(EPOCH FROM (o.order_estimated_delivery - o.order_delivered_customer)) / 86400)
                                                                   AS avg_days_early_late,
    AVG(r.review_score)                                            AS avg_review_score,
    SUM(CASE WHEN r.review_score = 5 THEN 1 ELSE 0 END) * 100.0 /
        NULLIF(COUNT(r.review_score), 0)                           AS pct_5star,
    SUM(oi.price + oi.freight_value)                               AS total_gmv
FROM orders o
JOIN customers c           USING (customer_id)
JOIN order_items oi        USING (order_id)
JOIN sellers s             USING (seller_id)
JOIN products p            USING (product_id)
LEFT JOIN product_category_translation pct USING (product_category_name)
LEFT JOIN order_reviews r  USING (order_id)
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer IS NOT NULL
GROUP BY s.seller_state, c.customer_state, pct.product_category_name_english;


-- ── 5. Revenue trend with month-over-month and year-over-year growth ─────────
CREATE OR REPLACE VIEW vw_revenue_trend AS
WITH monthly AS (
    SELECT
        DATE_TRUNC('month', o.order_purchase_timestamp)::DATE      AS month,
        COUNT(DISTINCT o.order_id)                                  AS orders,
        COUNT(DISTINCT c.customer_unique_id)                        AS unique_customers,
        SUM(oi.price + oi.freight_value)                            AS gmv,
        AVG(oi.price + oi.freight_value)                            AS avg_order_value
    FROM orders o
    JOIN customers c    USING (customer_id)
    JOIN order_items oi USING (order_id)
    WHERE o.order_status = 'delivered'
    GROUP BY DATE_TRUNC('month', o.order_purchase_timestamp)
)
SELECT *,
    gmv - LAG(gmv) OVER (ORDER BY month)                           AS mom_gmv_abs,
    ROUND((gmv / NULLIF(LAG(gmv) OVER (ORDER BY month), 0) - 1) * 100, 2)
                                                                   AS mom_gmv_pct,
    ROUND((gmv / NULLIF(LAG(gmv, 12) OVER (ORDER BY month), 0) - 1) * 100, 2)
                                                                   AS yoy_gmv_pct
FROM monthly
ORDER BY month;
