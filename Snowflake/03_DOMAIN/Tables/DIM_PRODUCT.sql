-- =============================================================================
-- TABLE: TECHTREND_DB.DOMAIN.DIM_PRODUCT
-- =============================================================================
-- Purpose:    Product dimension with historical price and attribute tracking
-- Layer:      03_DOMAIN (Dimensional Model - Analytics)
-- Pattern:    Slowly Changing Dimension Type 2 (Price History)
-- Grain:      One row per product per version (price/category change)
-- Author:     Elliott Fairhall
-- Created:    2026-01-17
-- Modified:   2026-02-16
-- =============================================================================
-- SCD Type 2 Design:
--   - Track price changes for historical margin analysis
--   - Track category reclassifications for trend analysis
--   - Track warranty period changes
--   - Each change creates new version with new PRODUCT_KEY
--   - Point-in-time accuracy: FCT_SALES uses PRODUCT_KEY valid at sale time
-- =============================================================================
-- Business Rules:
--   - CURRENT_PRICE: Sale price to customers (includes markup)
--   - COST_PRICE: Cost from supplier (for margin calculations)
--   - WARRANTY_MONTHS: Standard warranty period (0 = no warranty)
--   - EFFECTIVE_FROM/TO: Version validity period for point-in-time lookups
--   - IS_CURRENT: TRUE for latest version (optimization for most queries)
-- =============================================================================
-- Dependencies:
--   Upstream:   TECHTREND_DB.ODS.ODS_PRODUCT (deduplicated source)
--   Downstream: TECHTREND_DB.DOMAIN.FCT_SALES (uses PRODUCT_KEY)
--               TECHTREND_DB.DOMAIN.FCT_INVENTORY_SNAPSHOT (uses PRODUCT_KEY)
--               TECHTREND_DB.DOMAIN.PRC_LOAD_DIM_PRODUCT (load procedure)
-- =============================================================================
-- Data Flow:
--   1. Source OLTP → STG_PRODUCT (raw load)
--   2. STRM_STG_PRODUCT captures changes
--   3. VW_ODS_PRODUCT deduplicates stream data
--   4. PRC_MERGE_ODS_PRODUCT merges to ODS_PRODUCT
--   5. PRC_LOAD_DIM_PRODUCT loads dimension with SCD Type 2 logic
--   6. FCT_SALES joins to PRODUCT_KEY valid at transaction time
-- =============================================================================
-- Performance Optimization:
--   - Clustered on (IS_CURRENT, PRODUCT_ID) for current version lookups
--   - Search optimization on PRODUCT_KEY and PRODUCT_ID for point lookups
--   - Expected: 1,000 products × 3 versions avg = 3,000 rows
-- =============================================================================

CREATE TABLE IF NOT EXISTS TECHTREND_DB.DOMAIN.DIM_PRODUCT (
    -- ==========================================================================
    -- Surrogate Key (Changes with Each Version)
    -- ==========================================================================
    PRODUCT_KEY             NUMBER          IDENTITY(1,1) PRIMARY KEY
                            COMMENT 'Surrogate key - unique per product version',

    -- ==========================================================================
    -- Natural Key (Business Identifier)
    -- ==========================================================================
    PRODUCT_ID              NUMBER          NOT NULL
                            COMMENT 'Natural key from source system (OLTP product ID)',

    -- ==========================================================================
    -- Product Identification
    -- ==========================================================================
    PRODUCT_NAME            VARCHAR(255)    NOT NULL
                            COMMENT 'Product display name',

    SKU                     VARCHAR(50)     NOT NULL
                            COMMENT 'Stock Keeping Unit - unique product code',

    CATEGORY                VARCHAR(100)    NOT NULL
                            COMMENT 'Product category (Laptops, Smartphones, Accessories, etc.)',

    SUBCATEGORY             VARCHAR(100)    NULL
                            COMMENT 'Product subcategory for detailed classification',

    BRAND                   VARCHAR(100)    NULL
                            COMMENT 'Manufacturer brand (Apple, Samsung, Dell, etc.)',

    DESCRIPTION             VARCHAR(1000)   NULL
                            COMMENT 'Product description for display',

    -- ==========================================================================
    -- Pricing Attributes (SCD Type 2 Tracked)
    -- ==========================================================================
    CURRENT_PRICE           NUMBER(10,2)    NOT NULL
                            COMMENT 'Current sale price (including VAT)',

    COST_PRICE              NUMBER(10,2)    NOT NULL
                            COMMENT 'Cost from supplier (for margin calculation)',

    CURRENCY                VARCHAR(3)      NOT NULL DEFAULT 'GBP'
                            COMMENT 'Price currency code (ISO 4217)',

    -- ==========================================================================
    -- Product Attributes
    -- ==========================================================================
    WARRANTY_MONTHS         NUMBER(3)       NULL DEFAULT 12
                            COMMENT 'Standard warranty period in months (0 = no warranty)',

    IS_ACTIVE               BOOLEAN         NOT NULL DEFAULT TRUE
                            COMMENT 'FALSE if product discontinued or out of stock',

    -- ==========================================================================
    -- SCD Type 2 Tracking
    -- ==========================================================================
    EFFECTIVE_FROM          TIMESTAMP_NTZ   NOT NULL
                            COMMENT 'Version start timestamp (inclusive)',

    EFFECTIVE_TO            TIMESTAMP_NTZ   NULL
                            COMMENT 'Version end timestamp (exclusive). NULL = current version',

    IS_CURRENT              BOOLEAN         NOT NULL DEFAULT TRUE
                            COMMENT 'TRUE for current active version (optimization flag)',

    -- ==========================================================================
    -- Data Lineage
    -- ==========================================================================
    SOURCE_SYSTEM           VARCHAR(50)     NOT NULL DEFAULT 'TECHTREND_OLTP'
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
COMMENT = 'Product dimension with SCD Type 2 for price and category history. Used for historical margin analysis and product performance tracking.';

-- =============================================================================
-- CLUSTERING STRATEGY
-- =============================================================================
-- Optimize for current version lookups (most common query pattern)
ALTER TABLE TECHTREND_DB.DOMAIN.DIM_PRODUCT
    CLUSTER BY (IS_CURRENT, PRODUCT_ID);

-- =============================================================================
-- SEARCH OPTIMIZATION
-- =============================================================================
-- Fast lookups on surrogate and natural keys
ALTER TABLE TECHTREND_DB.DOMAIN.DIM_PRODUCT
    ADD SEARCH OPTIMIZATION ON EQUALITY(PRODUCT_KEY, PRODUCT_ID);

-- =============================================================================
-- SAMPLE QUERIES
-- =============================================================================

-- Get current version of all active products
-- SELECT
--     PRODUCT_KEY,
--     PRODUCT_ID,
--     PRODUCT_NAME,
--     CATEGORY,
--     CURRENT_PRICE,
--     COST_PRICE,
--     (CURRENT_PRICE - COST_PRICE) AS MARGIN,
--     ((CURRENT_PRICE - COST_PRICE) / CURRENT_PRICE * 100) AS MARGIN_PCT
-- FROM TECHTREND_DB.DOMAIN.DIM_PRODUCT
-- WHERE IS_CURRENT = TRUE
--   AND IS_ACTIVE = TRUE
-- ORDER BY CATEGORY, PRODUCT_NAME;

-- Get price history for a specific product
-- SELECT
--     PRODUCT_KEY,
--     PRODUCT_ID,
--     PRODUCT_NAME,
--     CURRENT_PRICE,
--     COST_PRICE,
--     EFFECTIVE_FROM,
--     EFFECTIVE_TO,
--     IS_CURRENT
-- FROM TECHTREND_DB.DOMAIN.DIM_PRODUCT
-- WHERE PRODUCT_ID = 101
-- ORDER BY EFFECTIVE_FROM DESC;

-- Find products with recent price changes
-- SELECT
--     PRODUCT_ID,
--     PRODUCT_NAME,
--     CURRENT_PRICE,
--     LAG(CURRENT_PRICE) OVER (PARTITION BY PRODUCT_ID ORDER BY EFFECTIVE_FROM) AS previous_price,
--     CURRENT_PRICE - LAG(CURRENT_PRICE) OVER (PARTITION BY PRODUCT_ID ORDER BY EFFECTIVE_FROM) AS price_change,
--     EFFECTIVE_FROM AS change_date
-- FROM TECHTREND_DB.DOMAIN.DIM_PRODUCT
-- WHERE EFFECTIVE_FROM >= DATEADD('day', -30, CURRENT_DATE())
-- ORDER BY EFFECTIVE_FROM DESC;

-- =============================================================================
-- DATA QUALITY RULES
-- =============================================================================
-- Validation rules in 05_GOVERNANCE/03_DATA_QUALITY.sql:
--   - DQ_PRODUCT_PRICE_POSITIVE: CURRENT_PRICE > 0
--   - DQ_PRODUCT_COST_POSITIVE: COST_PRICE >= 0
--   - DQ_PRODUCT_MARGIN_VALID: CURRENT_PRICE > COST_PRICE
--   - DQ_PRODUCT_SCD_VALID: Only one IS_CURRENT = TRUE per PRODUCT_ID
-- =============================================================================

-- =============================================================================
-- MAINTENANCE NOTES
-- =============================================================================
-- 1. Load procedure: PRC_LOAD_DIM_PRODUCT (SCD Type 2)
-- 2. Run daily after ODS layer loads
-- 3. Price changes create new versions automatically
-- 4. Monitor for excessive versioning (may indicate data quality issues)
-- 5. Archive versions older than 5 years for compliance
-- =============================================================================
