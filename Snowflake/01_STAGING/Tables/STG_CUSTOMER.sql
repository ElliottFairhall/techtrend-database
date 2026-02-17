-- =================================================================
-- TABLE: TECHTREND_DB.STAGING.STG_CUSTOMER
-- =================================================================
CREATE TABLE IF NOT EXISTS TECHTREND_DB.STAGING.STG_CUSTOMER (
    CUSTOMER_ID NUMBER,
    NAME VARCHAR(255),
    EMAIL VARCHAR(255),
    PHONE VARCHAR(20),
    ADDRESS_STREET VARCHAR(255),
    ADDRESS_CITY VARCHAR(255),
    ADDRESS_COUNTY VARCHAR(255),
    ADDRESS_POSTCODE VARCHAR(10),
    CREATED_ON TIMESTAMP_NTZ
) COMMENT = 'Raw customer landing table';
