-- =============================================================================
-- DATA QUALITY FRAMEWORK - Validation Rules and Monitoring
-- =============================================================================
-- Purpose:    Implement data quality checks, validation rules, and anomaly detection
-- Pattern:    Data Quality Dimensions (Accuracy, Completeness, Consistency, Timeliness)
-- Author:     Elliott Fairhall
-- Created:    2026-01-17
-- =============================================================================
-- Data Governance Concepts Demonstrated:
--   - Six dimensions of data quality
--   - Automated data quality scoring
--   - Anomaly detection using statistical methods
--   - Data quality dashboard views
--   - Alert generation for quality issues
-- =============================================================================

USE SCHEMA TECHTREND_DB.UTILS;

-- =============================================================================
-- DATA QUALITY LOG TABLE
-- =============================================================================

CREATE TABLE IF NOT EXISTS TECHTREND_DB.UTILS.DQ_VALIDATION_LOG (
    VALIDATION_ID NUMBER IDENTITY (1, 1) PRIMARY KEY,
    RUN_TS TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    TABLE_NAME VARCHAR(100) NOT NULL,
    RULE_NAME VARCHAR(100) NOT NULL,
    RULE_CATEGORY VARCHAR(50) NOT NULL COMMENT 'Completeness, Accuracy, Consistency, Timeliness, Uniqueness, Validity',
    SEVERITY VARCHAR(20) NOT NULL COMMENT 'CRITICAL, HIGH, MEDIUM, LOW, INFO',
    TOTAL_RECORDS NUMBER NOT NULL,
    PASSED_RECORDS NUMBER NOT NULL,
    FAILED_RECORDS NUMBER NOT NULL,
    PASS_RATE NUMBER(5, 2) NOT NULL COMMENT 'Percentage of records passing',
    THRESHOLD NUMBER(5, 2) NOT NULL COMMENT 'Minimum acceptable pass rate',
    IS_PASSED BOOLEAN NOT NULL COMMENT 'TRUE if pass_rate >= threshold',
    SAMPLE_FAILURES VARIANT NULL COMMENT 'JSON array of sample failing records',
    NOTES VARCHAR(1000) NULL
)
COMMENT = 'Logs data quality validation results for monitoring and trending.';

-- =============================================================================
-- DATA QUALITY RULES TABLE
-- =============================================================================

CREATE TABLE IF NOT EXISTS TECHTREND_DB.UTILS.DQ_RULES (
    RULE_ID NUMBER IDENTITY (1, 1) PRIMARY KEY,
    RULE_NAME VARCHAR(100) NOT NULL UNIQUE,
    TABLE_NAME VARCHAR(100) NOT NULL,
    COLUMN_NAME VARCHAR(100) NULL,
    RULE_CATEGORY VARCHAR(50) NOT NULL,
    RULE_SQL VARCHAR(10000) NOT NULL COMMENT 'SQL to count failures (returns count of bad records)',
    SEVERITY VARCHAR(20) NOT NULL DEFAULT 'MEDIUM',
    THRESHOLD NUMBER(5, 2) NOT NULL DEFAULT 99.00 COMMENT 'Minimum pass rate',
    IS_ACTIVE BOOLEAN NOT NULL DEFAULT TRUE,
    DESCRIPTION VARCHAR(500) NULL,
    CREATED_TS TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    MODIFIED_TS TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Configuration table for data quality rules.';

-- =============================================================================
-- POPULATE DATA QUALITY RULES
-- =============================================================================

INSERT INTO TECHTREND_DB.UTILS.DQ_RULES (
    RULE_NAME, TABLE_NAME, COLUMN_NAME, RULE_CATEGORY, RULE_SQL, SEVERITY, THRESHOLD, DESCRIPTION
)
VALUES
-- COMPLETENESS Rules (Required fields are populated)
('DQ_CUSTOMER_EMAIL_NOT_NULL', 'DOMAIN.DIM_CUSTOMER', 'EMAIL', 'Completeness',
 'SELECT COUNT(*) FROM TECHTREND_DB.DOMAIN.DIM_CUSTOMER WHERE IS_CURRENT = TRUE AND EMAIL IS NULL',
 'CRITICAL', 100.00, 'All current customers must have email address'),

('DQ_CUSTOMER_NAME_NOT_NULL', 'DOMAIN.DIM_CUSTOMER', 'CUSTOMER_NAME', 'Completeness',
 'SELECT COUNT(*) FROM TECHTREND_DB.DOMAIN.DIM_CUSTOMER WHERE IS_CURRENT = TRUE AND CUSTOMER_NAME IS NULL',
 'CRITICAL', 100.00, 'All current customers must have name'),

('DQ_PRODUCT_PRICE_NOT_NULL', 'DOMAIN.DIM_PRODUCT', 'CURRENT_PRICE', 'Completeness',
 'SELECT COUNT(*) FROM TECHTREND_DB.DOMAIN.DIM_PRODUCT WHERE IS_CURRENT = TRUE AND CURRENT_PRICE IS NULL',
 'CRITICAL', 100.00, 'All current products must have price'),

('DQ_SALES_DATE_NOT_NULL', 'DOMAIN.FCT_SALES', 'SALE_DATE_KEY', 'Completeness',
 'SELECT COUNT(*) FROM TECHTREND_DB.DOMAIN.FCT_SALES WHERE SALE_DATE_KEY IS NULL',
 'CRITICAL', 100.00, 'All sales must have date'),

-- ACCURACY Rules (Values are correct/valid)
('DQ_PRODUCT_PRICE_POSITIVE', 'DOMAIN.DIM_PRODUCT', 'CURRENT_PRICE', 'Accuracy',
 'SELECT COUNT(*) FROM TECHTREND_DB.DOMAIN.DIM_PRODUCT WHERE IS_CURRENT = TRUE AND CURRENT_PRICE <= 0',
 'HIGH', 99.90, 'Product prices must be positive'),

('DQ_SALES_QUANTITY_POSITIVE', 'DOMAIN.FCT_SALES', 'QUANTITY', 'Accuracy',
 'SELECT COUNT(*) FROM TECHTREND_DB.DOMAIN.FCT_SALES WHERE QUANTITY <= 0',
 'HIGH', 99.90, 'Sales quantities must be positive'),

('DQ_TIMESHEET_HOURS_REASONABLE', 'DOMAIN.FCT_TIMESHEET', 'HOURS_WORKED', 'Accuracy',
 'SELECT COUNT(*) FROM TECHTREND_DB.DOMAIN.FCT_TIMESHEET WHERE HOURS_WORKED < 0 OR HOURS_WORKED > 24',
 'HIGH', 99.90, 'Hours worked must be 0-24'),

('DQ_LOYALTY_POINTS_SIGNED', 'DOMAIN.FCT_LOYALTY', 'POINTS_AMOUNT', 'Accuracy',
 'SELECT COUNT(*) FROM TECHTREND_DB.DOMAIN.FCT_LOYALTY WHERE TRANSACTION_TYPE = ''EARN'' AND POINTS_AMOUNT < 0',
 'MEDIUM', 99.00, 'Earned points must be positive'),

-- VALIDITY Rules (Format validation)
('DQ_CUSTOMER_EMAIL_FORMAT', 'DOMAIN.DIM_CUSTOMER', 'EMAIL', 'Validity',
 'SELECT COUNT(*) FROM TECHTREND_DB.DOMAIN.DIM_CUSTOMER WHERE IS_CURRENT = TRUE AND EMAIL IS NOT NULL AND NOT REGEXP_LIKE(EMAIL, ''^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}$'')',
 'MEDIUM', 99.00, 'Email must be valid format'),

('DQ_CUSTOMER_POSTCODE_UK', 'DOMAIN.DIM_CUSTOMER', 'ADDRESS_POSTCODE', 'Validity',
 'SELECT COUNT(*) FROM TECHTREND_DB.DOMAIN.DIM_CUSTOMER WHERE IS_CURRENT = TRUE AND ADDRESS_POSTCODE IS NOT NULL AND NOT REGEXP_LIKE(ADDRESS_POSTCODE, ''^[A-Z]{1,2}[0-9][A-Z0-9]? ?[0-9][A-Z]{2}$'')',
 'LOW', 95.00, 'UK postcode must be valid format'),

('DQ_STORE_POSTCODE_UK', 'DOMAIN.DIM_STORE', 'POSTCODE', 'Validity',
 'SELECT COUNT(*) FROM TECHTREND_DB.DOMAIN.DIM_STORE WHERE IS_ACTIVE = TRUE AND NOT REGEXP_LIKE(POSTCODE, ''^[A-Z]{1,2}[0-9][A-Z0-9]? ?[0-9][A-Z]{2}$'')',
 'MEDIUM', 100.00, 'Store postcode must be valid UK format'),

-- UNIQUENESS Rules (No duplicates)
('DQ_CUSTOMER_EMAIL_UNIQUE', 'DOMAIN.DIM_CUSTOMER', 'EMAIL', 'Uniqueness',
 'SELECT COUNT(*) FROM (SELECT EMAIL FROM TECHTREND_DB.DOMAIN.DIM_CUSTOMER WHERE IS_CURRENT = TRUE GROUP BY EMAIL HAVING COUNT(*) > 1)',
 'HIGH', 100.00, 'Customer emails must be unique for current records'),

('DQ_PRODUCT_SKU_UNIQUE', 'DOMAIN.DIM_PRODUCT', 'PRODUCT_SKU', 'Uniqueness',
 'SELECT COUNT(*) FROM (SELECT PRODUCT_SKU FROM TECHTREND_DB.DOMAIN.DIM_PRODUCT WHERE IS_CURRENT = TRUE AND PRODUCT_SKU IS NOT NULL GROUP BY PRODUCT_SKU HAVING COUNT(*) > 1)',
 'HIGH', 100.00, 'Product SKUs must be unique'),

('DQ_STAFF_PAYROLL_UNIQUE', 'DOMAIN.DIM_STAFF', 'PAYROLL_NUMBER', 'Uniqueness',
 'SELECT COUNT(*) FROM (SELECT PAYROLL_NUMBER FROM TECHTREND_DB.DOMAIN.DIM_STAFF WHERE IS_CURRENT = TRUE AND PAYROLL_NUMBER IS NOT NULL GROUP BY PAYROLL_NUMBER HAVING COUNT(*) > 1)',
 'CRITICAL', 100.00, 'Payroll numbers must be unique'),

-- CONSISTENCY Rules (Cross-table integrity)
('DQ_SALES_VALID_CUSTOMER', 'DOMAIN.FCT_SALES', 'CUSTOMER_KEY', 'Consistency',
 'SELECT COUNT(*) FROM TECHTREND_DB.DOMAIN.FCT_SALES f LEFT JOIN TECHTREND_DB.DOMAIN.DIM_CUSTOMER c ON f.CUSTOMER_KEY = c.CUSTOMER_KEY WHERE c.CUSTOMER_KEY IS NULL',
 'CRITICAL', 100.00, 'All sales must reference valid customer'),

('DQ_SALES_VALID_PRODUCT', 'DOMAIN.FCT_SALES', 'PRODUCT_KEY', 'Consistency',
 'SELECT COUNT(*) FROM TECHTREND_DB.DOMAIN.FCT_SALES f LEFT JOIN TECHTREND_DB.DOMAIN.DIM_PRODUCT p ON f.PRODUCT_KEY = p.PRODUCT_KEY WHERE p.PRODUCT_KEY IS NULL',
 'CRITICAL', 100.00, 'All sales must reference valid product'),

('DQ_SALES_VALID_STORE', 'DOMAIN.FCT_SALES', 'STORE_KEY', 'Consistency',
 'SELECT COUNT(*) FROM TECHTREND_DB.DOMAIN.FCT_SALES f LEFT JOIN TECHTREND_DB.DOMAIN.DIM_STORE s ON f.STORE_KEY = s.STORE_KEY WHERE s.STORE_KEY IS NULL',
 'CRITICAL', 100.00, 'All sales must reference valid store'),

('DQ_PRODUCT_MARGIN_POSITIVE', 'DOMAIN.DIM_PRODUCT', 'MARGIN_PERCENT', 'Consistency',
 'SELECT COUNT(*) FROM TECHTREND_DB.DOMAIN.DIM_PRODUCT WHERE IS_CURRENT = TRUE AND CURRENT_PRICE < COST_PRICE',
 'HIGH', 99.00, 'Product price should exceed cost (positive margin)'),

-- TIMELINESS Rules (Data freshness)
('DQ_SALES_RECENT_DATA', 'DOMAIN.FCT_SALES', NULL, 'Timeliness',
 'SELECT CASE WHEN MAX(DW_INSERT_TS) < DATEADD(HOUR, -24, CURRENT_TIMESTAMP()) THEN 1 ELSE 0 END FROM TECHTREND_DB.DOMAIN.FCT_SALES',
 'HIGH', 100.00, 'Sales data should be loaded within last 24 hours'),

('DQ_INVENTORY_SNAPSHOT_CURRENT', 'DOMAIN.FCT_INVENTORY_SNAPSHOT', NULL, 'Timeliness',
 'SELECT CASE WHEN MAX(SNAPSHOT_DATE_KEY) < TO_NUMBER(TO_CHAR(DATEADD(DAY, -1, CURRENT_DATE()), ''YYYYMMDD'')) THEN 1 ELSE 0 END FROM TECHTREND_DB.DOMAIN.FCT_INVENTORY_SNAPSHOT',
 'HIGH', 100.00, 'Inventory snapshot should be from yesterday or today');

-- =============================================================================
-- STORED PROCEDURE: Run All Data Quality Checks
-- =============================================================================

CREATE OR REPLACE PROCEDURE TECHTREND_DB.UTILS.PRC_RUN_DATA_QUALITY()
RETURNS VARCHAR
LANGUAGE SQL
EXECUTE AS CALLER
AS
$$
DECLARE
    v_rule RECORD;
    v_total_count NUMBER;
    v_fail_count NUMBER;
    v_pass_rate NUMBER;
    v_is_passed BOOLEAN;
    v_rules_run NUMBER := 0;
    v_rules_failed NUMBER := 0;
BEGIN
    FOR v_rule IN (SELECT * FROM TECHTREND_DB.UTILS.DQ_RULES WHERE IS_ACTIVE = TRUE)
    DO
        -- Get total record count for the table
        EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM TECHTREND_DB.' || v_rule.TABLE_NAME
            INTO v_total_count;

        -- Execute the rule SQL to get failure count
        EXECUTE IMMEDIATE v_rule.RULE_SQL INTO v_fail_count;

        -- Calculate pass rate
        IF (v_total_count > 0) THEN
            v_pass_rate := ((v_total_count - v_fail_count) / v_total_count) * 100;
        ELSE
            v_pass_rate := 100;
        END IF;

        v_is_passed := v_pass_rate >= v_rule.THRESHOLD;

        -- Log the result
        INSERT INTO TECHTREND_DB.UTILS.DQ_VALIDATION_LOG (
            TABLE_NAME, RULE_NAME, RULE_CATEGORY, SEVERITY,
            TOTAL_RECORDS, PASSED_RECORDS, FAILED_RECORDS,
            PASS_RATE, THRESHOLD, IS_PASSED
        )
        VALUES (
            v_rule.TABLE_NAME, v_rule.RULE_NAME, v_rule.RULE_CATEGORY, v_rule.SEVERITY,
            v_total_count, v_total_count - v_fail_count, v_fail_count,
            v_pass_rate, v_rule.THRESHOLD, v_is_passed
        );

        v_rules_run := v_rules_run + 1;
        IF (NOT v_is_passed) THEN
            v_rules_failed := v_rules_failed + 1;
        END IF;
    END FOR;

    RETURN 'Data quality checks complete. Rules run: ' || v_rules_run || ', Failed: ' || v_rules_failed;
END;
$$;

-- =============================================================================
-- DATA QUALITY DASHBOARD VIEW
-- =============================================================================

CREATE OR REPLACE VIEW TECHTREND_DB.UTILS.VW_DQ_DASHBOARD AS
SELECT
    TABLE_NAME,
    RULE_CATEGORY,
    DATE_TRUNC('DAY', RUN_TS) AS CHECK_DATE,
    COUNT(*) AS RULES_RUN,
    SUM(CASE WHEN IS_PASSED THEN 1 ELSE 0 END) AS RULES_PASSED,
    SUM(CASE WHEN NOT IS_PASSED THEN 1 ELSE 0 END) AS RULES_FAILED,
    ROUND(AVG(PASS_RATE), 2) AS AVG_PASS_RATE,
    MIN(PASS_RATE) AS MIN_PASS_RATE,
    SUM(FAILED_RECORDS) AS TOTAL_FAILED_RECORDS
FROM TECHTREND_DB.UTILS.DQ_VALIDATION_LOG
GROUP BY DATE_TRUNC('DAY', RUN_TS), TABLE_NAME, RULE_CATEGORY
ORDER BY CHECK_DATE DESC, TABLE_NAME ASC, RULE_CATEGORY ASC;

-- =============================================================================
-- DATA QUALITY ALERTS VIEW
-- =============================================================================

CREATE OR REPLACE VIEW TECHTREND_DB.UTILS.VW_DQ_ALERTS AS
SELECT
    RUN_TS,
    TABLE_NAME,
    RULE_NAME,
    RULE_CATEGORY,
    SEVERITY,
    FAILED_RECORDS,
    PASS_RATE,
    THRESHOLD,
    NOTES
FROM TECHTREND_DB.UTILS.DQ_VALIDATION_LOG
WHERE IS_PASSED = FALSE
  AND RUN_TS >= DATEADD(DAY, -7, CURRENT_TIMESTAMP())
ORDER BY
    CASE SEVERITY
        WHEN 'CRITICAL' THEN 1
        WHEN 'HIGH' THEN 2
        WHEN 'MEDIUM' THEN 3
        WHEN 'LOW' THEN 4
        ELSE 5
    END,
    RUN_TS DESC;

-- =============================================================================
-- SCHEDULED TASK: Run Daily Data Quality Checks
-- =============================================================================

CREATE OR REPLACE TASK TECHTREND_DB.UTILS.TSK_DAILY_DQ_CHECK
    WAREHOUSE = COMPUTE_WH
    SCHEDULE = 'USING CRON 0 6 * * * UTC'  -- Run at 6 AM UTC daily
AS
    CALL TECHTREND_DB.UTILS.PRC_RUN_DATA_QUALITY();

-- Enable the task (requires ACCOUNTADMIN or task owner)
-- ALTER TASK TECHTREND_DB.UTILS.TSK_DAILY_DQ_CHECK RESUME;
