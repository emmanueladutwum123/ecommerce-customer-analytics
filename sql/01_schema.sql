-- ============================================================
-- Project 2: E-Commerce Customer Analytics (Olist dataset)
-- 8-table relational schema matching the Kaggle source files
-- ============================================================

CREATE TABLE IF NOT EXISTS customers (
    customer_id           VARCHAR(50) PRIMARY KEY,
    customer_unique_id    VARCHAR(50) NOT NULL,
    customer_zip_code     VARCHAR(10),
    customer_city         VARCHAR(100),
    customer_state        CHAR(2)
);

CREATE TABLE IF NOT EXISTS sellers (
    seller_id         VARCHAR(50) PRIMARY KEY,
    seller_zip_code   VARCHAR(10),
    seller_city       VARCHAR(100),
    seller_state      CHAR(2)
);

CREATE TABLE IF NOT EXISTS products (
    product_id              VARCHAR(50) PRIMARY KEY,
    product_category_name   VARCHAR(100),
    product_name_length     INT,
    product_description_length INT,
    product_photos_qty      INT,
    product_weight_g        NUMERIC(10, 2),
    product_length_cm       NUMERIC(8, 2),
    product_height_cm       NUMERIC(8, 2),
    product_width_cm        NUMERIC(8, 2)
);

CREATE TABLE IF NOT EXISTS product_category_translation (
    product_category_name            VARCHAR(100) PRIMARY KEY,
    product_category_name_english    VARCHAR(100)
);

CREATE TABLE IF NOT EXISTS orders (
    order_id                  VARCHAR(50) PRIMARY KEY,
    customer_id               VARCHAR(50) NOT NULL REFERENCES customers(customer_id),
    order_status              VARCHAR(20),
    order_purchase_timestamp  TIMESTAMP,
    order_approved_at         TIMESTAMP,
    order_delivered_carrier   TIMESTAMP,
    order_delivered_customer  TIMESTAMP,
    order_estimated_delivery  TIMESTAMP
);

CREATE TABLE IF NOT EXISTS order_items (
    order_id             VARCHAR(50) NOT NULL REFERENCES orders(order_id),
    order_item_id        INT         NOT NULL,
    product_id           VARCHAR(50) NOT NULL REFERENCES products(product_id),
    seller_id            VARCHAR(50) NOT NULL REFERENCES sellers(seller_id),
    shipping_limit_date  TIMESTAMP,
    price                NUMERIC(10, 2),
    freight_value        NUMERIC(10, 2),
    PRIMARY KEY (order_id, order_item_id)
);

CREATE TABLE IF NOT EXISTS order_payments (
    order_id              VARCHAR(50) NOT NULL REFERENCES orders(order_id),
    payment_sequential    INT         NOT NULL,
    payment_type          VARCHAR(30),
    payment_installments  INT,
    payment_value         NUMERIC(10, 2),
    PRIMARY KEY (order_id, payment_sequential)
);

CREATE TABLE IF NOT EXISTS order_reviews (
    review_id               VARCHAR(50) PRIMARY KEY,
    order_id                VARCHAR(50) NOT NULL REFERENCES orders(order_id),
    review_score            SMALLINT,
    review_comment_title    TEXT,
    review_comment_message  TEXT,
    review_creation_date    TIMESTAMP,
    review_answer_timestamp TIMESTAMP
);

-- Indexes
CREATE INDEX idx_orders_customer      ON orders(customer_id);
CREATE INDEX idx_orders_purchase_ts   ON orders(order_purchase_timestamp);
CREATE INDEX idx_order_items_order    ON order_items(order_id);
CREATE INDEX idx_order_items_product  ON order_items(product_id);
CREATE INDEX idx_order_items_seller   ON order_items(seller_id);
CREATE INDEX idx_order_reviews_order  ON order_reviews(order_id);
