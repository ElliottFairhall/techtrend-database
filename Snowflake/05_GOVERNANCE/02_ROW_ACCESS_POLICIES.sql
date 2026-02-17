-- =============================================================================
-- ROW ACCESS POLICIES - Row-Level Security (RLS)
-- =============================================================================
-- Purpose:    Implement row-level access control based on user context
-- Pattern:    Snowflake Row Access Policies with mapping tables
-- Author:     Elliott Fairhall
-- Created:    2026-01-17
-- =============================================================================
-- Data Governance Concepts Demonstrated:
--   - Row-Level Security (RLS) for data segregation
--   - Mapping table pattern for flexible access rules
--   - Store-based access (regional managers see their stores only)
--   - Customer data access (GDPR consent-based filtering)
--   - Temporal access (only see data within permitted date range)
-- =============================================================================

USE SCHEMA TECHTREND_DB.UTILS;

-- =============================================================================
-- ACCESS MAPPING TABLES
-- =============================================================================
-- These tables define which users/roles can access which data

-- Store Access Mapping: Who can see which stores
CREATE TABLE IF NOT EXISTS TECHTREND_DB.UTILS.ACCESS_STORE_MAPPING (
    MAPPING_ID          NUMBER          IDENTITY(1,1) PRIMARY KEY,
    USER_NAME           VARCHAR(100)    NOT NULL COMMENT 'Snowflake username or role',
    STORE_ID            NUMBER          NOT NULL COMMENT 'Store ID they can access',
    ACCESS_LEVEL        VARCHAR(20)     NOT NULL DEFAULT 'READ' COMMENT 'READ, WRITE, ADMIN',
    EFFECTIVE_FROM      DATE            NOT NULL DEFAULT CURRENT_DATE(),
    EFFECTIVE_TO        DATE            NULL COMMENT 'NULL = no end date',
    GRANTED_BY          VARCHAR(100)    NOT NULL DEFAULT CURRENT_USER(),
    GRANTED_TS          TIMESTAMP_NTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    CONSTRAINT UQ_STORE_ACCESS UNIQUE (USER_NAME, STORE_ID)
)
COMMENT = 'Mapping table for store-level row access control.';

-- Region Access Mapping: Regional managers see all stores in their region
CREATE TABLE IF NOT EXISTS TECHTREND_DB.UTILS.ACCESS_REGION_MAPPING (
    MAPPING_ID          NUMBER          IDENTITY(1,1) PRIMARY KEY,
    USER_NAME           VARCHAR(100)    NOT NULL,
    REGION              VARCHAR(50)     NOT NULL COMMENT 'UK region: London, South East, etc.',
    ACCESS_LEVEL        VARCHAR(20)     NOT NULL DEFAULT 'READ',
    EFFECTIVE_FROM      DATE            NOT NULL DEFAULT CURRENT_DATE(),
    EFFECTIVE_TO        DATE            NULL,
    GRANTED_BY          VARCHAR(100)    NOT NULL DEFAULT CURRENT_USER(),
    GRANTED_TS          TIMESTAMP_NTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    CONSTRAINT UQ_REGION_ACCESS UNIQUE (USER_NAME, REGION)
)
COMMENT = 'Mapping table for region-level row access control.';

-- =============================================================================
-- ROW ACCESS POLICY: Store-Based Access
-- =============================================================================
-- Users only see data for stores they're assigned to
-- Admin roles see all stores

CREATE OR REPLACE ROW ACCESS POLICY RAP_STORE_ACCESS AS (store_id NUMBER)
RETURNS BOOLEAN ->
    CASE
        -- Admins and analysts see all stores
        WHEN CURRENT_ROLE() IN ('TECHTREND_ADMIN', 'TECHTREND_DATA_STEWARD', 'TECHTREND_ANALYST')
            THEN TRUE
        -- Check store mapping for specific users
        WHEN EXISTS (
            SELECT 1 FROM TECHTREND_DB.UTILS.ACCESS_STORE_MAPPING m
            WHERE m.USER_NAME = CURRENT_USER()
              AND m.STORE_ID = store_id
              AND m.EFFECTIVE_FROM <= CURRENT_DATE()
              AND (m.EFFECTIVE_TO IS NULL OR m.EFFECTIVE_TO >= CURRENT_DATE())
        ) THEN TRUE
        -- Check region mapping (user sees all stores in their region)
        WHEN EXISTS (
            SELECT 1 FROM TECHTREND_DB.UTILS.ACCESS_REGION_MAPPING r
            INNER JOIN TECHTREND_DB.DOMAIN.DIM_STORE s ON s.REGION = r.REGION
            WHERE r.USER_NAME = CURRENT_USER()
              AND s.STORE_ID = store_id
              AND r.EFFECTIVE_FROM <= CURRENT_DATE()
              AND (r.EFFECTIVE_TO IS NULL OR r.EFFECTIVE_TO >= CURRENT_DATE())
        ) THEN TRUE
        ELSE FALSE
    END
COMMENT = 'Store-based row access policy. Users see only stores they are assigned to.';

-- =============================================================================
-- ROW ACCESS POLICY: Customer GDPR Consent
-- =============================================================================
-- Only show customers who have given marketing consent (for marketing team)
-- Customer service sees all customers regardless

CREATE OR REPLACE ROW ACCESS POLICY RAP_CUSTOMER_CONSENT AS (customer_id NUMBER)
RETURNS BOOLEAN ->
    CASE
        -- These roles see all customers
        WHEN CURRENT_ROLE() IN ('TECHTREND_ADMIN', 'TECHTREND_DATA_STEWARD',
                                 'TECHTREND_CUSTOMER_SERVICE', 'TECHTREND_ANALYST')
            THEN TRUE
        -- Marketing only sees customers with consent
        WHEN CURRENT_ROLE() = 'TECHTREND_MARKETING' THEN
            EXISTS (
                SELECT 1 FROM TECHTREND_DB.DOMAIN.DIM_CUSTOMER c
                WHERE c.CUSTOMER_ID = customer_id
                  AND c.IS_CURRENT = TRUE
                  AND c.GDPR_CONSENT_FLAG = TRUE
            )
        ELSE FALSE
    END
COMMENT = 'GDPR consent-based row access for customer data. Marketing only sees consented customers.';

-- =============================================================================
-- ROW ACCESS POLICY: Temporal Access (Historical Data)
-- =============================================================================
-- Some roles can only see recent data (e.g., last 2 years)
-- Analysts and admins see full history

CREATE OR REPLACE ROW ACCESS POLICY RAP_TEMPORAL_ACCESS AS (sale_date DATE)
RETURNS BOOLEAN ->
    CASE
        -- Full history access
        WHEN CURRENT_ROLE() IN ('TECHTREND_ADMIN', 'TECHTREND_DATA_STEWARD', 'TECHTREND_ANALYST')
            THEN TRUE
        -- Store managers see 2 years
        WHEN CURRENT_ROLE() = 'TECHTREND_STORE_MANAGER'
            THEN sale_date >= DATEADD(YEAR, -2, CURRENT_DATE())
        -- Staff see 1 year
        WHEN CURRENT_ROLE() = 'TECHTREND_STAFF'
            THEN sale_date >= DATEADD(YEAR, -1, CURRENT_DATE())
        ELSE FALSE
    END
COMMENT = 'Temporal row access policy. Restricts historical data access by role.';

-- =============================================================================
-- ROW ACCESS POLICY: Staff Data (HR Sensitivity)
-- =============================================================================
-- Staff can only see their own records
-- Managers see their direct reports
-- HR sees all

CREATE OR REPLACE ROW ACCESS POLICY RAP_STAFF_ACCESS AS (staff_id NUMBER)
RETURNS BOOLEAN ->
    CASE
        -- HR and Admin see all staff
        WHEN CURRENT_ROLE() IN ('TECHTREND_ADMIN', 'TECHTREND_HR', 'TECHTREND_PAYROLL')
            THEN TRUE
        -- Managers see their direct reports
        WHEN CURRENT_ROLE() = 'TECHTREND_STORE_MANAGER' THEN
            EXISTS (
                SELECT 1 FROM TECHTREND_DB.DOMAIN.DIM_STAFF s
                WHERE s.STAFF_ID = staff_id
                  AND s.IS_CURRENT = TRUE
                  AND s.MANAGER_STAFF_ID IN (
                      SELECT ds.STAFF_ID FROM TECHTREND_DB.DOMAIN.DIM_STAFF ds
                      WHERE ds.CONTACT_EMAIL = CONCAT(CURRENT_USER(), '@techtrend.co.uk')
                        AND ds.IS_CURRENT = TRUE
                  )
            )
        -- Staff see only themselves
        ELSE EXISTS (
            SELECT 1 FROM TECHTREND_DB.DOMAIN.DIM_STAFF s
            WHERE s.STAFF_ID = staff_id
              AND s.IS_CURRENT = TRUE
              AND s.CONTACT_EMAIL = CONCAT(CURRENT_USER(), '@techtrend.co.uk')
        )
    END
COMMENT = 'Staff row access policy. Staff see themselves, managers see reports, HR sees all.';

-- =============================================================================
-- APPLY ROW ACCESS POLICIES TO TABLES
-- =============================================================================

-- Sales Fact - Store-based and temporal access
ALTER TABLE IF EXISTS TECHTREND_DB.DOMAIN.FCT_SALES
    ADD ROW ACCESS POLICY RAP_STORE_ACCESS ON (STORE_KEY);

-- Timesheet Fact - Staff access (employees see own timesheets)
ALTER TABLE IF EXISTS TECHTREND_DB.DOMAIN.FCT_TIMESHEET
    ADD ROW ACCESS POLICY RAP_STAFF_ACCESS ON (STAFF_KEY);

-- Loyalty Fact - Store-based access
ALTER TABLE IF EXISTS TECHTREND_DB.DOMAIN.FCT_LOYALTY
    ADD ROW ACCESS POLICY RAP_STORE_ACCESS ON (STORE_KEY);

-- Inventory Snapshot - Store-based access
ALTER TABLE IF EXISTS TECHTREND_DB.DOMAIN.FCT_INVENTORY_SNAPSHOT
    ADD ROW ACCESS POLICY RAP_STORE_ACCESS ON (STORE_KEY);

-- Customer Dimension - GDPR consent filtering for marketing
ALTER TABLE IF EXISTS TECHTREND_DB.DOMAIN.DIM_CUSTOMER
    ADD ROW ACCESS POLICY RAP_CUSTOMER_CONSENT ON (CUSTOMER_ID);

-- Staff Dimension - HR sensitivity
ALTER TABLE IF EXISTS TECHTREND_DB.DOMAIN.DIM_STAFF
    ADD ROW ACCESS POLICY RAP_STAFF_ACCESS ON (STAFF_ID);

-- =============================================================================
-- SAMPLE DATA FOR ACCESS MAPPING
-- =============================================================================

-- Grant store access to sample users
INSERT INTO TECHTREND_DB.UTILS.ACCESS_STORE_MAPPING (USER_NAME, STORE_ID, ACCESS_LEVEL)
VALUES
    ('john_manager', 1, 'ADMIN'),
    ('john_manager', 2, 'READ'),
    ('sarah_supervisor', 3, 'READ'),
    ('sarah_supervisor', 4, 'READ');

-- Grant region access to regional managers
INSERT INTO TECHTREND_DB.UTILS.ACCESS_REGION_MAPPING (USER_NAME, REGION, ACCESS_LEVEL)
VALUES
    ('emma_regional', 'London', 'READ'),
    ('david_regional', 'South East', 'READ'),
    ('michael_regional', 'North West', 'READ');

-- =============================================================================
-- VERIFICATION QUERIES
-- =============================================================================

-- Check row access policies on a table
-- SELECT * FROM TABLE(INFORMATION_SCHEMA.POLICY_REFERENCES(
--     REF_ENTITY_NAME => 'TECHTREND_DB.DOMAIN.FCT_SALES',
--     REF_ENTITY_DOMAIN => 'TABLE'
-- ));

-- Test row access as different users
-- USE ROLE TECHTREND_STORE_MANAGER;
-- SELECT COUNT(*) FROM TECHTREND_DB.DOMAIN.FCT_SALES;  -- Should only see assigned stores
