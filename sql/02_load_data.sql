-- Load Olist CSVs into PostgreSQL
-- Run from project root: psql -d ecommerce -f sql/02_load_data.sql

\copy customers (customer_id, customer_unique_id, customer_zip_code, customer_city, customer_state) FROM 'data/olist_customers_dataset.csv' CSV HEADER;

\copy sellers (seller_id, seller_zip_code, seller_city, seller_state) FROM 'data/olist_sellers_dataset.csv' CSV HEADER;

\copy product_category_translation FROM 'data/product_category_name_translation.csv' CSV HEADER;

-- Products: load via staging to handle missing columns gracefully
CREATE TEMP TABLE products_stage (
    product_id VARCHAR(50),
    product_category_name VARCHAR(100),
    product_name_length INT,
    product_description_length INT,
    product_photos_qty INT,
    product_weight_g NUMERIC,
    product_length_cm NUMERIC,
    product_height_cm NUMERIC,
    product_width_cm NUMERIC
);
\copy products_stage FROM 'data/olist_products_dataset.csv' CSV HEADER;
INSERT INTO products SELECT * FROM products_stage ON CONFLICT DO NOTHING;
DROP TABLE products_stage;

\copy orders (order_id, customer_id, order_status, order_purchase_timestamp, order_approved_at, order_delivered_carrier, order_delivered_customer, order_estimated_delivery) FROM 'data/olist_orders_dataset.csv' CSV HEADER;

\copy order_items (order_id, order_item_id, product_id, seller_id, shipping_limit_date, price, freight_value) FROM 'data/olist_order_items_dataset.csv' CSV HEADER;

\copy order_payments (order_id, payment_sequential, payment_type, payment_installments, payment_value) FROM 'data/olist_order_payments_dataset.csv' CSV HEADER;

-- Reviews: CSV has extra columns, use staging
CREATE TEMP TABLE reviews_stage (
    review_id VARCHAR(50),
    order_id VARCHAR(50),
    review_score SMALLINT,
    review_comment_title TEXT,
    review_comment_message TEXT,
    review_creation_date TIMESTAMP,
    review_answer_timestamp TIMESTAMP
);
\copy reviews_stage FROM 'data/olist_order_reviews_dataset.csv' CSV HEADER;
INSERT INTO order_reviews SELECT * FROM reviews_stage ON CONFLICT (review_id) DO NOTHING;
DROP TABLE reviews_stage;

-- Row counts
SELECT 'customers'    AS table_name, COUNT(*) FROM customers
UNION ALL SELECT 'sellers',          COUNT(*) FROM sellers
UNION ALL SELECT 'products',         COUNT(*) FROM products
UNION ALL SELECT 'orders',           COUNT(*) FROM orders
UNION ALL SELECT 'order_items',      COUNT(*) FROM order_items
UNION ALL SELECT 'order_payments',   COUNT(*) FROM order_payments
UNION ALL SELECT 'order_reviews',    COUNT(*) FROM order_reviews;
