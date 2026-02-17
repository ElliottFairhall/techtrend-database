-- =================================================================
-- TABLE: TECHTREND_DB.ODS.ODS_PRODUCT
-- =================================================================
CREATE TABLE IF NOT EXISTS TECHTREND_DB.ODS.ODS_PRODUCT (
    PRODUCT_ID NUMBER PRIMARY KEY COMMENT 'Natural key',
    NAME VARCHAR(255) COMMENT 'Product name',
    CATEGORY VARCHAR(255) COMMENT 'Product category',
    STOCK_LEVEL NUMBER COMMENT 'Stock quantity',
    REORDER_LEVEL NUMBER COMMENT 'Reorder threshold',
    PRICE NUMBER(10, 2) COMMENT 'Sale price',
    COST_PRICE NUMBER(10, 2) COMMENT 'Cost price',
    WARRANTY_PERIOD NUMBER COMMENT 'Warranty months',
    CREATED_ON TIMESTAMP_NTZ COMMENT 'Source timestamp',
    MD5_HASH VARCHAR(32) COMMENT 'Change tracking hash',
    DW_INSERT_TS TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP(),
    DW_UPDATE_TS TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Historical ODS record store for products';
