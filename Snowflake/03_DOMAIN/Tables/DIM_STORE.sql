-- =============================================================================
-- TABLE: TECHTREND_DB.DOMAIN.DIM_STORE
-- =============================================================================
-- Purpose:    Store location dimension with operational attributes
-- Layer:      03_DOMAIN (Dimensional Model - Analytics)
-- Pattern:    Slowly Changing Dimension Type 1 (Overwrite, No History)
-- Grain:      One row per physical store location
-- Author:     Elliott Fairhall
-- Created:    2026-01-17
-- Modified:   2026-02-16
-- =============================================================================
-- SCD Type 1 Design:
--   - Store attributes change infrequently and history not needed
--   - Manager changes, hours updates overwrite previous values
--   - Location changes rare (would create new STORE_ID)
--   - Optimized for current state queries (most common pattern)
-- =============================================================================
-- Business Rules:
--   - STORE_ID: Unique identifier for physical location
--   - REGION: UK geographic region for regional analysis
--   - OPENING_HOURS: Standard operating hours (may vary by day)
--   - IS_ACTIVE: FALSE if store closed/relocated
-- =============================================================================
-- Dependencies:
--   Upstream:   TECHTREND_DB.ODS.ODS_STORE (deduplicated source)
--   Downstream: TECHTREND_DB.DOMAIN.FCT_SALES (uses STORE_KEY)
--               TECHTREND_DB.DOMAIN.FCT_TIMESHEET (uses STORE_KEY)
--               TECHTREND_DB.DOMAIN.FCT_INVENTORY_SNAPSHOT (uses STORE_KEY)
-- =============================================================================
-- Data Flow:
--   1. Source OLTP → STG_STORE (raw load)
--   2. STRM_STG_STORE captures changes
--   3. VW_ODS_STORE deduplicates stream data
--   4. PRC_MERGE_ODS_STORE merges to ODS_STORE
--   5. PRC_LOAD_DIM_STORE loads dimension (SCD Type 1 - overwrite)
--   6. FCT_SALES/FCT_TIMESHEET join to current STORE_KEY
-- =============================================================================
-- Performance Optimization:
--   - Clustered on (IS_ACTIVE, REGION) for active store queries by region
--   - Search optimization on STORE_KEY and STORE_ID
--   - Small dimension (~30 stores) - fully cached in memory
-- =============================================================================

CREATE TABLE IF NOT EXISTS TECHTREND_DB.DOMAIN.DIM_STORE (
    -- ==========================================================================
    -- Surrogate Key (Stable - Does Not Change)
    -- ==========================================================================
    STORE_KEY               NUMBER          IDENTITY(1,1) PRIMARY KEY
                            COMMENT 'Surrogate key - unique identifier for store',

    -- ==========================================================================
    -- Natural Key (Business Identifier)
    -- ==========================================================================
    STORE_ID                NUMBER          NOT NULL UNIQUE
                            COMMENT 'Natural key from source system (OLTP store ID)',

    -- ==========================================================================
    -- Store Identification
    -- ==========================================================================
    STORE_NAME              VARCHAR(255)    NOT NULL
                            COMMENT 'Store name/location identifier (e.g., "TechTrend Manchester")',

    STORE_CODE              VARCHAR(10)     NULL
                            COMMENT 'Short store code for reporting (e.g., "MCR")',

    -- ==========================================================================
    -- Location Attributes
    -- ==========================================================================
    ADDRESS_STREET          VARCHAR(255)    NULL
                            COMMENT 'Street address of store',

    ADDRESS_CITY            VARCHAR(100)    NOT NULL
                            COMMENT 'City/town name',

    ADDRESS_COUNTY          VARCHAR(100)    NULL
                            COMMENT 'County (UK administrative area)',

    ADDRESS_POSTCODE        VARCHAR(10)     NOT NULL
                            COMMENT 'UK postcode (e.g., M1 1AA)',

    ADDRESS_COUNTRY         VARCHAR(50)     NOT NULL DEFAULT 'United Kingdom'
                            COMMENT 'Country name',

    -- ==========================================================================
    -- Regional Attributes
    -- ==========================================================================
    REGION                  VARCHAR(50)     NOT NULL
                            COMMENT 'UK region: London, North West, Yorkshire, etc.',

    -- ==========================================================================
    -- Operational Attributes
    -- ==========================================================================
    MANAGER_NAME            VARCHAR(255)    NULL
                            COMMENT 'Current store manager name',

    MANAGER_STAFF_ID        NUMBER          NULL
                            COMMENT 'FK to DIM_STAFF.STAFF_ID for manager',

    OPENING_HOURS           VARCHAR(100)    NULL
                            COMMENT 'Standard hours (e.g., "Mon-Sat 9am-6pm, Sun 10am-4pm")',

    PHONE_NUMBER            VARCHAR(20)     NULL
                            COMMENT 'Store contact phone number',

    EMAIL_ADDRESS           VARCHAR(255)    NULL
                            COMMENT 'Store contact email',

    -- ==========================================================================
    -- Store Classification
    -- ==========================================================================
    STORE_TYPE              VARCHAR(50)     NOT NULL DEFAULT 'Retail'
                            COMMENT 'Store type: Retail, Outlet, Flagship, etc.',

    STORE_SIZE_SQ_FT        NUMBER(10)      NULL
                            COMMENT 'Store floor space in square feet',

    -- ==========================================================================
    -- Status Flags
    -- ==========================================================================
    IS_ACTIVE               BOOLEAN         NOT NULL DEFAULT TRUE
                            COMMENT 'FALSE if store closed or relocated',

    OPENING_DATE            DATE            NULL
                            COMMENT 'Store opening date',

    CLOSING_DATE            DATE            NULL
                            COMMENT 'Store closing date (if IS_ACTIVE = FALSE)',

    -- ==========================================================================
    -- Data Lineage
    -- ==========================================================================
    SOURCE_SYSTEM           VARCHAR(50)     NOT NULL DEFAULT 'TECHTREND_OLTP'
                            COMMENT 'Source system identifier',

    -- ==========================================================================
    -- Audit Columns
    -- ==========================================================================
    DW_INSERT_TS            TIMESTAMP_NTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP()
                            COMMENT 'Record creation timestamp',

    DW_UPDATE_TS            TIMESTAMP_NTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP()
                            COMMENT 'Last update timestamp (SCD Type 1 overwrites)'
)
COMMENT = 'Store dimension with SCD Type 1 (overwrite). Contains location, operational, and regional attributes for store-level analysis.';

-- =============================================================================
-- CLUSTERING STRATEGY
-- =============================================================================
-- Optimize for active store queries by region
ALTER TABLE TECHTREND_DB.DOMAIN.DIM_STORE
    CLUSTER BY (IS_ACTIVE, REGION);

-- =============================================================================
-- SEARCH OPTIMIZATION
-- =============================================================================
-- Fast lookups on keys
ALTER TABLE TECHTREND_DB.DOMAIN.DIM_STORE
    ADD SEARCH OPTIMIZATION ON EQUALITY(STORE_KEY, STORE_ID);

-- =============================================================================
-- SAMPLE QUERIES
-- =============================================================================

-- Get all active stores by region
-- SELECT
--     STORE_KEY,
--     STORE_ID,
--     STORE_NAME,
--     ADDRESS_CITY,
--     REGION,
--     MANAGER_NAME,
--     OPENING_HOURS
-- FROM TECHTREND_DB.DOMAIN.DIM_STORE
-- WHERE IS_ACTIVE = TRUE
-- ORDER BY REGION, STORE_NAME;

-- Store count by region
-- SELECT
--     REGION,
--     COUNT(*) AS store_count,
--     SUM(STORE_SIZE_SQ_FT) AS total_sq_ft,
--     AVG(STORE_SIZE_SQ_FT) AS avg_sq_ft
-- FROM TECHTREND_DB.DOMAIN.DIM_STORE
-- WHERE IS_ACTIVE = TRUE
-- GROUP BY REGION
-- ORDER BY store_count DESC;

-- Stores opened in last 12 months
-- SELECT
--     STORE_NAME,
--     ADDRESS_CITY,
--     REGION,
--     OPENING_DATE,
--     MANAGER_NAME
-- FROM TECHTREND_DB.DOMAIN.DIM_STORE
-- WHERE OPENING_DATE >= DATEADD('month', -12, CURRENT_DATE())
-- ORDER BY OPENING_DATE DESC;

-- =============================================================================
-- DATA QUALITY RULES
-- =============================================================================
-- Validation rules in 05_GOVERNANCE/03_DATA_QUALITY.sql:
--   - DQ_STORE_NAME_NOT_NULL: All stores must have name
--   - DQ_STORE_POSTCODE_VALID: UK postcode format validation
--   - DQ_STORE_UNIQUE: Only one active store per STORE_ID
-- =============================================================================

-- =============================================================================
-- MAINTENANCE NOTES
-- =============================================================================
-- 1. Load procedure: PRC_LOAD_DIM_STORE (SCD Type 1 - simple MERGE)
-- 2. Run daily after ODS layer loads
-- 3. Small dimension - full table scan is fast
-- 4. Manager changes update DW_UPDATE_TS
-- 5. Store closures: Set IS_ACTIVE = FALSE, CLOSING_DATE = date
-- =============================================================================
