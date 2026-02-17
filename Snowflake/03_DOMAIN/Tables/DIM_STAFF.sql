-- =============================================================================
-- TABLE: TECHTREND_DB.DOMAIN.DIM_STAFF
-- =============================================================================
-- Purpose:    Staff/employee dimension with employment history tracking
-- Layer:      03_DOMAIN (Dimensional Model - Analytics)
-- Pattern:    Slowly Changing Dimension Type 2 (Employment History)
-- Grain:      One row per staff member per employment version
-- Author:     Elliott Fairhall
-- Created:    2026-01-17
-- Modified:   2026-02-16
-- =============================================================================
-- SCD Type 2 Design:
--   - Track position changes (promotions, role changes)
--   - Track pay rate changes (for historical payroll accuracy)
--   - Track manager changes (organizational hierarchy)
--   - Track store transfers (location changes)
--   - Critical for HR analytics and historical timesheet calculations
-- =============================================================================
-- Business Rules:
--   - EFFECTIVE_FROM/TO: Version validity for point-in-time payroll
--   - HOURLY_RATE: Pay rate at this version (for accurate historical payroll)
--   - POSITION: Job title at this version
--   - IS_CURRENT: TRUE for current employment version
--   - IS_ACTIVE: FALSE if employee terminated
-- =============================================================================
-- Dependencies:
--   Upstream:   TECHTREND_DB.ODS.ODS_STAFF (deduplicated source)
--   Downstream: TECHTREND_DB.DOMAIN.FCT_TIMESHEET (uses STAFF_KEY)
--               TECHTREND_DB.DOMAIN.PRC_LOAD_DIM_STAFF (load procedure)
-- =============================================================================
-- Data Flow:
--   1. Source OLTP (HR system) → STG_STAFF (raw load)
--   2. STRM_STG_STAFF captures changes
--   3. VW_ODS_STAFF deduplicates stream data
--   4. PRC_MERGE_ODS_STAFF merges to ODS_STAFF
--   5. PRC_LOAD_DIM_STAFF loads dimension with SCD Type 2 logic
--   6. FCT_TIMESHEET joins to STAFF_KEY valid at shift date
-- =============================================================================
-- Performance Optimization:
--   - Clustered on (IS_CURRENT, STORE_ID) for current staff by store
--   - Search optimization on STAFF_KEY and STAFF_ID
--   - Expected: 200 staff × 2 versions avg = 400 rows
-- =============================================================================

CREATE TABLE IF NOT EXISTS TECHTREND_DB.DOMAIN.DIM_STAFF (
    -- ==========================================================================
    -- Surrogate Key (Changes with Each Version)
    -- ==========================================================================
    STAFF_KEY               NUMBER          IDENTITY(1,1) PRIMARY KEY
                            COMMENT 'Surrogate key - unique per staff version',

    -- ==========================================================================
    -- Natural Key (Business Identifier)
    -- ==========================================================================
    STAFF_ID                NUMBER          NOT NULL
                            COMMENT 'Natural key from HR system (employee ID)',

    -- ==========================================================================
    -- Personal Information (PII - Apply Masking Policies)
    -- ==========================================================================
    FIRST_NAME              VARCHAR(100)    NOT NULL
                            COMMENT 'First name (PII - apply masking policy)',

    LAST_NAME               VARCHAR(100)    NOT NULL
                            COMMENT 'Last name (PII - apply masking policy)',

    CONTACT_EMAIL           VARCHAR(255)    NULL
                            COMMENT 'Work email address (PII - apply masking policy)',

    CONTACT_PHONE           VARCHAR(20)     NULL
                            COMMENT 'Contact phone number (PII - apply masking policy)',

    -- ==========================================================================
    -- Employment Attributes (SCD Type 2 Tracked)
    -- ==========================================================================
    POSITION                VARCHAR(100)    NOT NULL
                            COMMENT 'Job title/position (tracked for promotion history)',

    STORE_ID                NUMBER          NOT NULL
                            COMMENT 'Assigned store location (tracked for transfer history)',

    MANAGER_STAFF_ID        NUMBER          NULL
                            COMMENT 'Direct manager STAFF_ID (tracked for reporting line changes)',

    HOURLY_RATE             NUMBER(10,2)    NOT NULL
                            COMMENT 'Hourly pay rate (tracked for payroll accuracy)',

    EMPLOYMENT_TYPE         VARCHAR(50)     NOT NULL DEFAULT 'Full-time'
                            COMMENT 'Employment type: Full-time, Part-time, Contract',

    -- ==========================================================================
    -- Employment Dates
    -- ==========================================================================
    HIRE_DATE               DATE            NOT NULL
                            COMMENT 'Original hire date (never changes)',

    TERMINATION_DATE        DATE            NULL
                            COMMENT 'Employment end date (if IS_ACTIVE = FALSE)',

    -- ==========================================================================
    -- Status Flags
    -- ==========================================================================
    IS_ACTIVE               BOOLEAN         NOT NULL DEFAULT TRUE
                            COMMENT 'FALSE if employee terminated',

    -- ==========================================================================
    -- SCD Type 2 Tracking
    -- ==========================================================================
    EFFECTIVE_FROM          TIMESTAMP_NTZ   NOT NULL
                            COMMENT 'Version start timestamp (inclusive)',

    EFFECTIVE_TO            TIMESTAMP_NTZ   NULL
                            COMMENT 'Version end timestamp (exclusive). NULL = current version',

    IS_CURRENT              BOOLEAN         NOT NULL DEFAULT TRUE
                            COMMENT 'TRUE for current active version',

    -- ==========================================================================
    -- Data Lineage
    -- ==========================================================================
    SOURCE_SYSTEM           VARCHAR(50)     NOT NULL DEFAULT 'TECHTREND_HR'
                            COMMENT 'Source system identifier',

    -- ==========================================================================
    -- Change Detection
    -- ==========================================================================
    MD5_HASH                VARCHAR(32)     NOT NULL
                            COMMENT 'Hash of tracked attributes for change detection',

    -- ==========================================================================
    -- Audit Columns
    -- ==========================================================================
    DW_INSERT_TS            TIMESTAMP_NTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP()
                            COMMENT 'Record creation timestamp',

    DW_UPDATE_TS            TIMESTAMP_NTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP()
                            COMMENT 'Last update timestamp'
)
COMMENT = 'Staff dimension with SCD Type 2 for employment history. Tracks position, pay rate, manager, and store changes for accurate historical payroll.';

-- =============================================================================
-- CLUSTERING STRATEGY
-- =============================================================================
-- Optimize for current staff queries by store
ALTER TABLE TECHTREND_DB.DOMAIN.DIM_STAFF
    CLUSTER BY (IS_CURRENT, STORE_ID);

-- =============================================================================
-- SEARCH OPTIMIZATION
-- =============================================================================
-- Fast lookups on keys
ALTER TABLE TECHTREND_DB.DOMAIN.DIM_STAFF
    ADD SEARCH OPTIMIZATION ON EQUALITY(STAFF_KEY, STAFF_ID);

-- =============================================================================
-- SAMPLE QUERIES
-- =============================================================================

-- Get current staff roster by store
-- SELECT
--     s.STAFF_KEY,
--     s.STAFF_ID,
--     s.FIRST_NAME || ' ' || s.LAST_NAME AS full_name,
--     s.POSITION,
--     st.STORE_NAME,
--     s.HOURLY_RATE,
--     s.EMPLOYMENT_TYPE,
--     s.HIRE_DATE
-- FROM TECHTREND_DB.DOMAIN.DIM_STAFF s
-- JOIN TECHTREND_DB.DOMAIN.DIM_STORE st
--     ON s.STORE_ID = st.STORE_ID
-- WHERE s.IS_CURRENT = TRUE
--   AND s.IS_ACTIVE = TRUE
-- ORDER BY st.STORE_NAME, s.POSITION, s.LAST_NAME;

-- Get employment history for a staff member
-- SELECT
--     STAFF_KEY,
--     STAFF_ID,
--     FIRST_NAME || ' ' || LAST_NAME AS full_name,
--     POSITION,
--     STORE_ID,
--     HOURLY_RATE,
--     EFFECTIVE_FROM,
--     EFFECTIVE_TO,
--     IS_CURRENT
-- FROM TECHTREND_DB.DOMAIN.DIM_STAFF
-- WHERE STAFF_ID = 501
-- ORDER BY EFFECTIVE_FROM DESC;

-- Find recent promotions (position changes)
-- SELECT
--     STAFF_ID,
--     FIRST_NAME || ' ' || LAST_NAME AS full_name,
--     LAG(POSITION) OVER (PARTITION BY STAFF_ID ORDER BY EFFECTIVE_FROM) AS old_position,
--     POSITION AS new_position,
--     HOURLY_RATE,
--     EFFECTIVE_FROM AS promotion_date
-- FROM TECHTREND_DB.DOMAIN.DIM_STAFF
-- WHERE EFFECTIVE_FROM >= DATEADD('month', -6, CURRENT_DATE())
--   AND LAG(POSITION) OVER (PARTITION BY STAFF_ID ORDER BY EFFECTIVE_FROM) IS NOT NULL
-- ORDER BY EFFECTIVE_FROM DESC;

-- =============================================================================
-- DATA QUALITY RULES
-- =============================================================================
-- Validation rules in 05_GOVERNANCE/03_DATA_QUALITY.sql:
--   - DQ_STAFF_RATE_POSITIVE: HOURLY_RATE > 0
--   - DQ_STAFF_SCD_VALID: Only one IS_CURRENT = TRUE per STAFF_ID
--   - DQ_STAFF_HIRE_DATE: HIRE_DATE <= EFFECTIVE_FROM
-- =============================================================================

-- =============================================================================
-- MAINTENANCE NOTES
-- =============================================================================
-- 1. Load procedure: PRC_LOAD_DIM_STAFF (SCD Type 2)
-- 2. Run daily after ODS layer loads
-- 3. Position/pay rate changes create new versions
-- 4. Terminations: Set IS_ACTIVE = FALSE, TERMINATION_DATE
-- 5. PII data: Apply masking policies (see 05_GOVERNANCE/01_MASKING_POLICIES.sql)
-- =============================================================================
