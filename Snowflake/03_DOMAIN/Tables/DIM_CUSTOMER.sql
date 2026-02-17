-- =============================================================================
-- DIM_CUSTOMER: Customer Dimension with SCD Type 2
-- =============================================================================
-- Purpose:    Track customer attributes with full history for address changes
-- Pattern:    SCD Type 2 (preserve history with effective dating)
-- Grain:      One row per customer per version
-- Author:     Elliott Fairhall
-- Created:    2026-01-17
-- =============================================================================
-- Data Modeling Concepts Demonstrated:
--   - Slowly Changing Dimension Type 2 (historical tracking)
--   - Surrogate key vs natural key separation
--   - Effective dating with IS_CURRENT flag
--   - Customer segmentation attributes
--   - PII data markers for governance
--   - MD5 hash for change detection
-- =============================================================================

CREATE TABLE IF NOT EXISTS TECHTREND_DB.DOMAIN.DIM_CUSTOMER (
    -- Surrogate Key (auto-increment, version-specific)
    CUSTOMER_KEY            NUMBER          IDENTITY(1,1) PRIMARY KEY
                            COMMENT 'Surrogate key - unique per customer version',

    -- Natural Key (business identifier)
    CUSTOMER_ID             NUMBER          NOT NULL
                            COMMENT 'Natural key from source system',

    -- Customer Attributes
    CUSTOMER_NAME           VARCHAR(255)    NOT NULL
                            COMMENT 'Full customer name (PII)',
    EMAIL                   VARCHAR(255)    NOT NULL
                            COMMENT 'Email address (PII - apply masking policy)',
    PHONE                   VARCHAR(20)     NULL
                            COMMENT 'UK phone number (PII - apply masking policy)',

    -- Address (UK format)
    ADDRESS_STREET          VARCHAR(255)    NULL
                            COMMENT 'Street address line (PII)',
    ADDRESS_CITY            VARCHAR(100)    NULL
                            COMMENT 'City/Town name',
    ADDRESS_COUNTY          VARCHAR(100)    NULL
                            COMMENT 'County (UK administrative area)',
    ADDRESS_POSTCODE        VARCHAR(10)     NULL
                            COMMENT 'UK postcode format (e.g., SW1A 1AA)',
    ADDRESS_REGION          VARCHAR(50)     NULL
                            COMMENT 'UK region derived from postcode',

    -- Loyalty Programme
    LOYALTY_MEMBER_FLAG     BOOLEAN         NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if active loyalty member',
    LOYALTY_TIER            VARCHAR(20)     NULL
                            COMMENT 'Loyalty tier: Bronze, Silver, Gold, Platinum',
    LOYALTY_POINTS_BALANCE  NUMBER          NULL
                            COMMENT 'Current points balance',
    LOYALTY_ENROLMENT_DATE  DATE            NULL
                            COMMENT 'Date joined loyalty programme',

    -- Customer Segmentation (derived attributes)
    CUSTOMER_SEGMENT        VARCHAR(50)     NULL
                            COMMENT 'RFM segment: High Value, Regular, At Risk, Lapsed',
    LIFETIME_VALUE_BAND     VARCHAR(20)     NULL
                            COMMENT 'LTV band: Platinum, Gold, Silver, Bronze, Entry',
    PURCHASE_FREQUENCY      VARCHAR(20)     NULL
                            COMMENT 'Frequency: Weekly, Monthly, Quarterly, Annual, Inactive',

    -- Acquisition
    FIRST_PURCHASE_DATE     DATE            NULL
                            COMMENT 'Date of first purchase (acquisition date)',
    FIRST_PURCHASE_STORE_ID NUMBER          NULL
                            COMMENT 'Store of first purchase',
    ACQUISITION_CHANNEL     VARCHAR(50)     NULL
                            COMMENT 'How acquired: Store, Online, Referral, Marketing',

    -- Customer Status
    IS_ACTIVE               BOOLEAN         NOT NULL DEFAULT TRUE
                            COMMENT 'FALSE if customer churned/deleted/GDPR removed',
    GDPR_CONSENT_FLAG       BOOLEAN         NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if marketing consent given',
    GDPR_CONSENT_DATE       DATE            NULL
                            COMMENT 'Date consent was provided',

    -- SCD Type 2 Tracking
    EFFECTIVE_FROM          TIMESTAMP_NTZ   NOT NULL
                            COMMENT 'Record validity start (inclusive)',
    EFFECTIVE_TO            TIMESTAMP_NTZ   NULL
                            COMMENT 'Record validity end (exclusive). NULL = current',
    IS_CURRENT              BOOLEAN         NOT NULL DEFAULT TRUE
                            COMMENT 'TRUE for the current active version',

    -- Data Lineage
    SOURCE_SYSTEM           VARCHAR(50)     NOT NULL DEFAULT 'TECHTREND_OLTP'
                            COMMENT 'Source system identifier',
    SOURCE_RECORD_ID        VARCHAR(100)    NULL
                            COMMENT 'Original record identifier in source',

    -- Change Detection
    MD5_HASH                VARCHAR(32)     NOT NULL
                            COMMENT 'Hash of tracked attributes for change detection',

    -- Audit Columns
    DW_INSERT_TS            TIMESTAMP_NTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP()
                            COMMENT 'Record insertion timestamp',
    DW_UPDATE_TS            TIMESTAMP_NTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP()
                            COMMENT 'Record last update timestamp'
)
COMMENT = 'Customer dimension with SCD Type 2 for address and segment changes. Contains PII requiring masking policies.';

-- Clustering for common query patterns
ALTER TABLE TECHTREND_DB.DOMAIN.DIM_CUSTOMER CLUSTER BY (IS_CURRENT, CUSTOMER_ID);

-- Search optimization for dimension lookups
ALTER TABLE TECHTREND_DB.DOMAIN.DIM_CUSTOMER ADD SEARCH OPTIMIZATION ON EQUALITY(CUSTOMER_KEY, CUSTOMER_ID);
