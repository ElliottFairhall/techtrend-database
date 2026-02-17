-- =================================================================
-- TABLE: TECHTREND_DB.STAGING.STG_PRODUCT
-- =================================================================
CREATE TABLE IF NOT EXISTS TECHTREND_DB.STAGING.STG_PRODUCT (
    PRODUCT_ID NUMBER COMMENT 'Natural key',
    NAME VARCHAR(255) COMMENT 'Product name',
    CATEGORY VARCHAR(255) COMMENT 'Product category',
    STOCK_LEVEL NUMBER COMMENT 'Stock quantity',
    REORDER_LEVEL NUMBER COMMENT 'Reorder threshold',
    PRICE NUMBER(10, 2) COMMENT 'Sale price',
    COST_PRICE NUMBER(10, 2) COMMENT 'Cost price',
    WARRANTY_PERIOD NUMBER COMMENT 'Warranty months',
    CREATED_ON TIMESTAMP_NTZ COMMENT 'Source timestamp'
)
COMMENT = 'Raw landing table for products';
