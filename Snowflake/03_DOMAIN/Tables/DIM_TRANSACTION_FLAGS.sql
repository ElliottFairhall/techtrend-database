-- =============================================================================
-- DIM_TRANSACTION_FLAGS: Junk Dimension for Transaction Boolean Flags
-- =============================================================================
-- Purpose:    Consolidate low-cardinality boolean flags into single dimension
-- Pattern:    Junk Dimension (Kimball pattern for miscellaneous flags)
-- Grain:      One row per unique combination of flags
-- Author:     Elliott Fairhall
-- Created:    2026-01-17
-- =============================================================================
-- Data Modeling Concepts Demonstrated:
--   - Junk Dimension pattern (consolidates boolean/low-cardinality attributes)
--   - Pre-computed combinations for query performance
--   - Reduces fact table width (1 FK instead of 7 boolean columns)
--   - Human-readable description for reporting
-- =============================================================================

CREATE TABLE IF NOT EXISTS TECHTREND_DB.DOMAIN.DIM_TRANSACTION_FLAGS (
    -- Surrogate Key (computed from flag combination)
    TRANSACTION_FLAGS_KEY NUMBER NOT NULL PRIMARY KEY
                            COMMENT 'Surrogate key - computed from flag combination',

    -- Individual Flags
    IS_ONLINE_ORDER BOOLEAN NOT NULL
                            COMMENT 'TRUE if order placed via website/app',
    IS_CLICK_COLLECT BOOLEAN NOT NULL
                            COMMENT 'TRUE if Click & Collect order',
    IS_GIFT_PURCHASE BOOLEAN NOT NULL
                            COMMENT 'TRUE if marked as gift (gift wrap, no price)',
    IS_TRADE_IN BOOLEAN NOT NULL
                            COMMENT 'TRUE if includes device trade-in',
    HAS_EXTENDED_WARRANTY BOOLEAN NOT NULL
                            COMMENT 'TRUE if extended warranty purchased',
    HAS_DISCOUNT_APPLIED BOOLEAN NOT NULL
                            COMMENT 'TRUE if any discount applied',
    HAS_LOYALTY_REDEMPTION BOOLEAN NOT NULL
                            COMMENT 'TRUE if loyalty points redeemed',

    -- Derived Attributes
    FLAGS_COUNT NUMBER NOT NULL
                            COMMENT 'Number of TRUE flags (0-7)',
    FLAGS_DESCRIPTION VARCHAR(255) NULL
                            COMMENT 'Human-readable summary of active flags',
    CHANNEL_TYPE VARCHAR(20) NOT NULL
                            COMMENT 'Derived: Online, Click & Collect, In-Store',

    -- Audit
    DW_INSERT_TS TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP()
                            COMMENT 'Record creation timestamp'
)
COMMENT = 'Junk dimension consolidating transaction boolean flags into single dimension for fact table efficiency.';

-- Pre-populate all 128 possible combinations (2^7)
-- This ensures the dimension is complete and lookups never fail
INSERT INTO TECHTREND_DB.DOMAIN.DIM_TRANSACTION_FLAGS
WITH FLAG_GENERATOR AS (
    SELECT ROW_NUMBER() OVER (ORDER BY 1) - 1 AS COMBO_ID
    FROM TABLE(GENERATOR(ROWCOUNT => 128))
),

FLAGS AS (
    SELECT
        COMBO_ID AS TRANSACTION_FLAGS_KEY,
        BITAND(COMBO_ID, 1) > 0 AS IS_ONLINE_ORDER,
        BITAND(COMBO_ID, 2) > 0 AS IS_CLICK_COLLECT,
        BITAND(COMBO_ID, 4) > 0 AS IS_GIFT_PURCHASE,
        BITAND(COMBO_ID, 8) > 0 AS IS_TRADE_IN,
        BITAND(COMBO_ID, 16) > 0 AS HAS_EXTENDED_WARRANTY,
        BITAND(COMBO_ID, 32) > 0 AS HAS_DISCOUNT_APPLIED,
        BITAND(COMBO_ID, 64) > 0 AS HAS_LOYALTY_REDEMPTION
    FROM FLAG_GENERATOR
)

SELECT
    TRANSACTION_FLAGS_KEY,
    IS_ONLINE_ORDER,
    IS_CLICK_COLLECT,
    IS_GIFT_PURCHASE,
    IS_TRADE_IN,
    HAS_EXTENDED_WARRANTY,
    HAS_DISCOUNT_APPLIED,
    HAS_LOYALTY_REDEMPTION,
    -- Count of TRUE flags
    (IFF(IS_ONLINE_ORDER, 1, 0)
     + IFF(IS_CLICK_COLLECT, 1, 0)
     + IFF(IS_GIFT_PURCHASE, 1, 0)
     + IFF(IS_TRADE_IN, 1, 0)
     + IFF(HAS_EXTENDED_WARRANTY, 1, 0)
     + IFF(HAS_DISCOUNT_APPLIED, 1, 0)
     + IFF(HAS_LOYALTY_REDEMPTION, 1, 0)) AS FLAGS_COUNT,
    -- Human-readable description
    NULLIF(TRIM(
        IFF(IS_ONLINE_ORDER, 'Online, ', '')
        || IFF(IS_CLICK_COLLECT, 'C&C, ', '')
        || IFF(IS_GIFT_PURCHASE, 'Gift, ', '')
        || IFF(IS_TRADE_IN, 'Trade-In, ', '')
        || IFF(HAS_EXTENDED_WARRANTY, 'Ext.Warranty, ', '')
        || IFF(HAS_DISCOUNT_APPLIED, 'Discount, ', '')
        || IFF(HAS_LOYALTY_REDEMPTION, 'Loyalty, ', ''),
    ', '), '') AS FLAGS_DESCRIPTION,
    -- Derived channel type
    CASE
        WHEN IS_CLICK_COLLECT THEN 'Click & Collect'
        WHEN IS_ONLINE_ORDER THEN 'Online'
        ELSE 'In-Store'
    END AS CHANNEL_TYPE,
    CURRENT_TIMESTAMP() AS DW_INSERT_TS
FROM FLAGS
WHERE NOT EXISTS (SELECT 1 FROM TECHTREND_DB.DOMAIN.DIM_TRANSACTION_FLAGS);
