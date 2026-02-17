-- =============================================================================
-- LOAD TEST DATA - Script to load CSV test data into Snowflake staging tables
-- =============================================================================
-- Purpose:    Load sample data from CSV files into staging tables for testing
-- Usage:      Run this script after creating the staging tables
-- Author:     Elliott Fairhall
-- Created:    2026-01-17
-- =============================================================================
-- Prerequisites:
--   1. Staging tables created (run 01_STAGING scripts)
--   2. CSV files uploaded to a Snowflake stage
--   3. Appropriate permissions granted
-- =============================================================================

-- Create file format for CSV files
CREATE OR REPLACE FILE FORMAT TECHTREND_DB.STAGING.CSV_FORMAT
    TYPE = 'CSV'
    FIELD_DELIMITER = ','
    SKIP_HEADER = 1
    NULL_IF = ('NULL', 'null', '')
    EMPTY_FIELD_AS_NULL = TRUE
    FIELD_OPTIONALLY_ENCLOSED_BY = '"'
    TIMESTAMP_FORMAT = 'YYYY-MM-DD HH24:MI:SS'
    DATE_FORMAT = 'YYYY-MM-DD'
    TIME_FORMAT = 'HH24:MI:SS'
COMMENT = 'CSV file format for loading test data';

-- Create internal stage for test data
CREATE OR REPLACE STAGE TECHTREND_DB.STAGING.TEST_DATA_STAGE
    FILE_FORMAT = TECHTREND_DB.STAGING.CSV_FORMAT
COMMENT = 'Internal stage for loading test CSV files';

-- =============================================================================
-- INSTRUCTIONS: Upload CSV files to the stage
-- =============================================================================
-- From SnowSQL or Snowflake UI:
--   PUT file://C:/path/to/Test_Data/STG_*.csv @TECHTREND_DB.STAGING.TEST_DATA_STAGE;
--
-- Or use Snowflake's web UI to upload files directly to the stage
-- =============================================================================

-- =============================================================================
-- LOAD DATA INTO STAGING TABLES
-- =============================================================================

-- Load Geography (load first - referenced by Store)
COPY INTO TECHTREND_DB.STAGING.STG_GEOGRAPHY
FROM @TECHTREND_DB.STAGING.TEST_DATA_STAGE/STG_GEOGRAPHY.csv
FILE_FORMAT = TECHTREND_DB.STAGING.CSV_FORMAT
ON_ERROR = 'CONTINUE';

-- Load Store (depends on Geography)
COPY INTO TECHTREND_DB.STAGING.STG_STORE
FROM @TECHTREND_DB.STAGING.TEST_DATA_STAGE/STG_STORE.csv
FILE_FORMAT = TECHTREND_DB.STAGING.CSV_FORMAT
ON_ERROR = 'CONTINUE';

-- Load Product
COPY INTO TECHTREND_DB.STAGING.STG_PRODUCT
FROM @TECHTREND_DB.STAGING.TEST_DATA_STAGE/STG_PRODUCT.csv
FILE_FORMAT = TECHTREND_DB.STAGING.CSV_FORMAT
ON_ERROR = 'CONTINUE';

-- Load Customer
COPY INTO TECHTREND_DB.STAGING.STG_CUSTOMER
FROM @TECHTREND_DB.STAGING.TEST_DATA_STAGE/STG_CUSTOMER.csv
FILE_FORMAT = TECHTREND_DB.STAGING.CSV_FORMAT
ON_ERROR = 'CONTINUE';

-- Load Staff (depends on Store)
COPY INTO TECHTREND_DB.STAGING.STG_STAFF
FROM @TECHTREND_DB.STAGING.TEST_DATA_STAGE/STG_STAFF.csv
FILE_FORMAT = TECHTREND_DB.STAGING.CSV_FORMAT
ON_ERROR = 'CONTINUE';

-- Load Purchase (depends on Customer, Store)
COPY INTO TECHTREND_DB.STAGING.STG_PURCHASE
FROM @TECHTREND_DB.STAGING.TEST_DATA_STAGE/STG_PURCHASE.csv
FILE_FORMAT = TECHTREND_DB.STAGING.CSV_FORMAT
ON_ERROR = 'CONTINUE';

-- Load Purchase Item (depends on Purchase, Product)
COPY INTO TECHTREND_DB.STAGING.STG_PURCHASE_ITEM
FROM @TECHTREND_DB.STAGING.TEST_DATA_STAGE/STG_PURCHASE_ITEM.csv
FILE_FORMAT = TECHTREND_DB.STAGING.CSV_FORMAT
ON_ERROR = 'CONTINUE';

-- Load Timesheet (depends on Staff)
COPY INTO TECHTREND_DB.STAGING.STG_TIMESHEET
FROM @TECHTREND_DB.STAGING.TEST_DATA_STAGE/STG_TIMESHEET.csv
FILE_FORMAT = TECHTREND_DB.STAGING.CSV_FORMAT
ON_ERROR = 'CONTINUE';

-- Load Loyalty Program (depends on Purchase, Customer, Store, Staff)
COPY INTO TECHTREND_DB.STAGING.STG_LOYALTY_PROGRAM
FROM @TECHTREND_DB.STAGING.TEST_DATA_STAGE/STG_LOYALTY_PROGRAM.csv
FILE_FORMAT = TECHTREND_DB.STAGING.CSV_FORMAT
ON_ERROR = 'CONTINUE';

-- Load Communication (depends on Customer)
COPY INTO TECHTREND_DB.STAGING.STG_COMMUNICATION
FROM @TECHTREND_DB.STAGING.TEST_DATA_STAGE/STG_COMMUNICATION.csv
FILE_FORMAT = TECHTREND_DB.STAGING.CSV_FORMAT
ON_ERROR = 'CONTINUE';

-- =============================================================================
-- VERIFY LOADED DATA
-- =============================================================================

SELECT
'STG_GEOGRAPHY' AS TABLE_NAME,
COUNT(*) AS ROW_COUNT
FROM TECHTREND_DB.STAGING.STG_GEOGRAPHY
UNION ALL
SELECT
'STG_STORE',
COUNT(*)
FROM TECHTREND_DB.STAGING.STG_STORE
UNION ALL
SELECT
'STG_PRODUCT',
COUNT(*)
FROM TECHTREND_DB.STAGING.STG_PRODUCT
UNION ALL
SELECT
'STG_CUSTOMER',
COUNT(*)
FROM TECHTREND_DB.STAGING.STG_CUSTOMER
UNION ALL
SELECT
'STG_STAFF',
COUNT(*)
FROM TECHTREND_DB.STAGING.STG_STAFF
UNION ALL
SELECT
'STG_PURCHASE',
COUNT(*)
FROM TECHTREND_DB.STAGING.STG_PURCHASE
UNION ALL
SELECT
'STG_PURCHASE_ITEM',
COUNT(*)
FROM TECHTREND_DB.STAGING.STG_PURCHASE_ITEM
UNION ALL
SELECT
'STG_TIMESHEET',
COUNT(*)
FROM TECHTREND_DB.STAGING.STG_TIMESHEET
UNION ALL
SELECT
'STG_LOYALTY_PROGRAM',
COUNT(*)
FROM TECHTREND_DB.STAGING.STG_LOYALTY_PROGRAM
UNION ALL
SELECT
'STG_COMMUNICATION',
COUNT(*)
FROM TECHTREND_DB.STAGING.STG_COMMUNICATION
ORDER BY TABLE_NAME;

-- =============================================================================
-- TRIGGER ODS MERGE PROCEDURES (after streams capture changes)
-- =============================================================================
-- Note: Wait for streams to capture the inserted data, then run:

-- CALL TECHTREND_DB.ODS.PRC_MERGE_ODS_GEOGRAPHY();
-- CALL TECHTREND_DB.ODS.PRC_MERGE_ODS_STORE();
-- CALL TECHTREND_DB.ODS.PRC_MERGE_ODS_PRODUCT();
-- CALL TECHTREND_DB.ODS.PRC_MERGE_ODS_CUSTOMER();
-- CALL TECHTREND_DB.ODS.PRC_MERGE_ODS_STAFF();
-- CALL TECHTREND_DB.ODS.PRC_MERGE_ODS_PURCHASE();
-- CALL TECHTREND_DB.ODS.PRC_MERGE_ODS_PURCHASE_ITEM();
-- CALL TECHTREND_DB.ODS.PRC_MERGE_ODS_TIMESHEET();
-- CALL TECHTREND_DB.ODS.PRC_MERGE_ODS_LOYALTY_PROGRAM();
-- CALL TECHTREND_DB.ODS.PRC_MERGE_ODS_COMMUNICATION();
