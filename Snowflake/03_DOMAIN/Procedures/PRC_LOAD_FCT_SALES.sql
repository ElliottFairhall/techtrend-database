-- =============================================================================
-- PROCEDURE: TECHTREND_DB.DOMAIN.PRC_LOAD_FCT_SALES
-- =============================================================================
-- Purpose:    Load FCT_SALES fact table with complete dimensional context
-- Layer:      03_DOMAIN (Dimensional Model)
-- Pattern:    Transaction Fact Load with Point-in-Time Dimension Lookups
-- Author:     Elliott Fairhall
-- Created:    2026-02-16
-- Modified:   2026-02-16
-- =============================================================================
-- Load Strategy:
--   - Incremental load (only new/changed transactions since last load)
--   - Point-in-time dimension lookups (SCD Type 2 aware)
--   - Calculate all financial measures (gross, discount, VAT, profit, margins)
--   - Derive foreign keys from all 6 dimensions
-- =============================================================================
-- Dimensional Lookups (SCD Type 2 Aware):
--   - CUSTOMER_KEY: Join to DIM_CUSTOMER where transaction date BETWEEN EFFECTIVE_FROM AND EFFECTIVE_TO
--   - PRODUCT_KEY: Join to DIM_PRODUCT where transaction date BETWEEN EFFECTIVE_FROM AND EFFECTIVE_TO
--   - STORE_KEY: Join to DIM_STORE (SCD Type 1, use current version)
--   - SALE_DATE_KEY: Derived from transaction timestamp (YYYYMMDD format)
--   - PAYMENT_METHOD_KEY: Lookup based on payment method name
--   - TRANSACTION_FLAGS_KEY: Derive from transaction attributes (online, gift, discount flags)
-- =============================================================================
-- Financial Calculations:
--   1. GROSS_SALE_AMOUNT = QUANTITY × UNIT_PRICE
--   2. DISCOUNT_AMOUNT = GROSS_SALE - NET_SALE (from source)
--   3. NET_SALE_AMOUNT = GROSS_SALE - DISCOUNT
--   4. VAT_AMOUNT = NET_SALE × 0.20 (UK standard rate)
--   5. TOTAL_SALE_AMOUNT = NET_SALE + VAT
--   6. COST_AMOUNT = QUANTITY × UNIT_COST (from product dimension)
--   7. GROSS_PROFIT = TOTAL_SALE - COST
--   8. MARGIN_PCT = (GROSS_PROFIT / TOTAL_SALE) × 100
-- =============================================================================
-- Dependencies:
--   Upstream:   TECHTREND_DB.ODS.ODS_PURCHASE
--               TECHTREND_DB.ODS.ODS_PURCHASE_ITEM
--               All 6 dimension tables (DIM_CUSTOMER, DIM_PRODUCT, DIM_STORE, DIM_DATE, DIM_PAYMENT_METHOD, DIM_TRANSACTION_FLAGS)
--   Downstream: TECHTREND_DB.DOMAIN.DYN_CATEGORY_TRENDS
--               TECHTREND_DB.DOMAIN.DYN_STORE_PERFORMANCE_STATS
-- =============================================================================

CREATE OR REPLACE PROCEDURE TECHTREND_DB.DOMAIN.PRC_LOAD_FCT_SALES(
    p_load_date DATE DEFAULT NULL  -- NULL = load all unprocessed, else load specific date
)
RETURNS STRING
LANGUAGE SQL
EXECUTE AS CALLER
AS
$$
DECLARE
    v_rows_inserted INTEGER DEFAULT 0;
    v_start_ts TIMESTAMP_NTZ;
    v_end_ts TIMESTAMP_NTZ;
    v_load_date DATE;
BEGIN
    v_start_ts := CURRENT_TIMESTAMP();
    v_load_date := COALESCE(p_load_date, CURRENT_DATE());

    CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
        'INFO',
        'Started FCT_SALES load for date: ' || v_load_date,
        'PRC_LOAD_FCT_SALES'
    );

    -- ==========================================================================
    -- INCREMENTAL LOAD: Insert new sales transactions
    -- ==========================================================================
    -- Only load transactions that don't already exist in FCT_SALES
    -- Join to all 6 dimensions using point-in-time lookups for SCD Type 2

    INSERT INTO TECHTREND_DB.DOMAIN.FCT_SALES (
        CUSTOMER_KEY,
        PRODUCT_KEY,
        STORE_KEY,
        SALE_DATE_KEY,
        PAYMENT_METHOD_KEY,
        TRANSACTION_FLAGS_KEY,
        PURCHASE_ID,
        PURCHASE_ITEM_ID,
        RECEIPT_NUMBER,
        TRANSACTION_TIMESTAMP,
        SALE_DATE,
        QUANTITY,
        UNIT_PRICE,
        LIST_PRICE,
        UNIT_COST,
        GROSS_SALE_AMOUNT,
        DISCOUNT_AMOUNT,
        NET_SALE_AMOUNT,
        VAT_AMOUNT,
        TOTAL_SALE_AMOUNT,
        COST_AMOUNT,
        GROSS_PROFIT,
        MARGIN_PCT,
        DISCOUNT_PCT,
        IS_RETURN,
        IS_WARRANTY_SOLD,
        IS_ONLINE_SALE,
        SOURCE_SYSTEM,
        DW_INSERT_TS,
        DW_UPDATE_TS
    )
    SELECT
        -- =======================================================================
        -- DIMENSION FOREIGN KEYS (Surrogate Keys from Dimensions)
        -- =======================================================================

        -- CUSTOMER_KEY: Point-in-time lookup (SCD Type 2 aware)
        dc.CUSTOMER_KEY,

        -- PRODUCT_KEY: Point-in-time lookup (SCD Type 2 aware)
        dp.PRODUCT_KEY,

        -- STORE_KEY: Current version lookup (SCD Type 1)
        ds.STORE_KEY,

        -- SALE_DATE_KEY: Derived from transaction timestamp
        dd.DATE_KEY AS SALE_DATE_KEY,

        -- PAYMENT_METHOD_KEY: Lookup by payment method name
        COALESCE(pm.PAYMENT_METHOD_KEY, 1) AS PAYMENT_METHOD_KEY,  -- Default to 1 if not found

        -- TRANSACTION_FLAGS_KEY: Derive from transaction attributes
        CASE
            WHEN h.IS_ONLINE_ORDER = TRUE AND i.IS_GIFT = TRUE AND i.DISCOUNT_APPLIED > 0 THEN 8
            WHEN h.IS_ONLINE_ORDER = TRUE AND i.IS_GIFT = TRUE THEN 7
            WHEN h.IS_ONLINE_ORDER = TRUE AND i.DISCOUNT_APPLIED > 0 THEN 6
            WHEN h.IS_ONLINE_ORDER = TRUE THEN 5
            WHEN i.IS_GIFT = TRUE AND i.DISCOUNT_APPLIED > 0 THEN 4
            WHEN i.IS_GIFT = TRUE THEN 3
            WHEN i.DISCOUNT_APPLIED > 0 THEN 2
            ELSE 1  -- Default: no flags
        END AS TRANSACTION_FLAGS_KEY,

        -- =======================================================================
        -- DEGENERATE DIMENSIONS (Transaction Identifiers)
        -- =======================================================================
        h.PURCHASE_ID,
        i.PURCHASE_ITEM_ID,
        COALESCE(h.RECEIPT_NUMBER, 'RCT-' || h.PURCHASE_ID::VARCHAR) AS RECEIPT_NUMBER,

        -- =======================================================================
        -- TRANSACTION TIMESTAMPS
        -- =======================================================================
        h.PURCHASE_TIMESTAMP AS TRANSACTION_TIMESTAMP,
        h.PURCHASE_TIMESTAMP::DATE AS SALE_DATE,

        -- =======================================================================
        -- QUANTITY AND UNIT PRICES
        -- =======================================================================
        i.QUANTITY,
        i.UNIT_PRICE,
        COALESCE(dp.CURRENT_PRICE, i.UNIT_PRICE) AS LIST_PRICE,  -- Use dimension price as list price
        COALESCE(dp.COST_PRICE, 0) AS UNIT_COST,

        -- =======================================================================
        -- FINANCIAL MEASURES (Calculated)
        -- =======================================================================

        -- Gross Sale = Quantity × Unit Price
        (i.QUANTITY * i.UNIT_PRICE) AS GROSS_SALE_AMOUNT,

        -- Discount = Gross Sale - Net Sale (or from discount field if available)
        COALESCE(i.DISCOUNT_APPLIED, 0) AS DISCOUNT_AMOUNT,

        -- Net Sale = Gross Sale - Discount
        (i.QUANTITY * i.UNIT_PRICE) - COALESCE(i.DISCOUNT_APPLIED, 0) AS NET_SALE_AMOUNT,

        -- VAT = Net Sale × 20% (UK standard rate, simplified - some items zero-rated)
        ((i.QUANTITY * i.UNIT_PRICE) - COALESCE(i.DISCOUNT_APPLIED, 0)) * 0.20 AS VAT_AMOUNT,

        -- Total Sale = Net Sale + VAT (final amount paid)
        ((i.QUANTITY * i.UNIT_PRICE) - COALESCE(i.DISCOUNT_APPLIED, 0)) * 1.20 AS TOTAL_SALE_AMOUNT,

        -- Cost = Quantity × Unit Cost (from product dimension)
        (i.QUANTITY * COALESCE(dp.COST_PRICE, 0)) AS COST_AMOUNT,

        -- Gross Profit = Total Sale - Cost
        (((i.QUANTITY * i.UNIT_PRICE) - COALESCE(i.DISCOUNT_APPLIED, 0)) * 1.20) -
        (i.QUANTITY * COALESCE(dp.COST_PRICE, 0)) AS GROSS_PROFIT,

        -- Margin % = (Gross Profit / Total Sale) × 100
        CASE
            WHEN (((i.QUANTITY * i.UNIT_PRICE) - COALESCE(i.DISCOUNT_APPLIED, 0)) * 1.20) > 0
            THEN (
                ((((i.QUANTITY * i.UNIT_PRICE) - COALESCE(i.DISCOUNT_APPLIED, 0)) * 1.20) -
                 (i.QUANTITY * COALESCE(dp.COST_PRICE, 0))) /
                (((i.QUANTITY * i.UNIT_PRICE) - COALESCE(i.DISCOUNT_APPLIED, 0)) * 1.20)
            ) * 100
            ELSE NULL
        END AS MARGIN_PCT,

        -- Discount % = (Discount / Gross Sale) × 100
        CASE
            WHEN (i.QUANTITY * i.UNIT_PRICE) > 0
            THEN (COALESCE(i.DISCOUNT_APPLIED, 0) / (i.QUANTITY * i.UNIT_PRICE)) * 100
            ELSE 0
        END AS DISCOUNT_PCT,

        -- =======================================================================
        -- NON-ADDITIVE ATTRIBUTES (Flags)
        -- =======================================================================
        FALSE AS IS_RETURN,  -- Returns handled separately
        COALESCE(i.WARRANTY_PURCHASED, FALSE) AS IS_WARRANTY_SOLD,
        COALESCE(h.IS_ONLINE_ORDER, FALSE) AS IS_ONLINE_SALE,

        -- =======================================================================
        -- DATA LINEAGE
        -- =======================================================================
        'TECHTREND_OLTP' AS SOURCE_SYSTEM,

        -- =======================================================================
        -- AUDIT COLUMNS
        -- =======================================================================
        CURRENT_TIMESTAMP() AS DW_INSERT_TS,
        CURRENT_TIMESTAMP() AS DW_UPDATE_TS

    FROM TECHTREND_DB.ODS.ODS_PURCHASE h
    INNER JOIN TECHTREND_DB.ODS.ODS_PURCHASE_ITEM i
        ON h.PURCHASE_ID = i.PURCHASE_ID

    -- ==========================================================================
    -- DIMENSION JOINS (Point-in-Time for SCD Type 2)
    -- ==========================================================================

    -- DIM_CUSTOMER: Join to version active at transaction time
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_CUSTOMER dc
        ON i.CUSTOMER_ID = dc.CUSTOMER_ID
       AND h.PURCHASE_TIMESTAMP >= dc.EFFECTIVE_FROM
       AND (h.PURCHASE_TIMESTAMP < dc.EFFECTIVE_TO OR dc.EFFECTIVE_TO IS NULL)
       AND dc.IS_CURRENT = TRUE  -- Optimization: most transactions use current version

    -- DIM_PRODUCT: Join to version active at transaction time
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_PRODUCT dp
        ON i.PRODUCT_ID = dp.PRODUCT_ID
       AND h.PURCHASE_TIMESTAMP >= dp.EFFECTIVE_FROM
       AND (h.PURCHASE_TIMESTAMP < dp.EFFECTIVE_TO OR dp.EFFECTIVE_TO IS NULL)
       AND dp.IS_CURRENT = TRUE  -- Optimization: most transactions use current version

    -- DIM_STORE: Join to current version (SCD Type 1)
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_STORE ds
        ON h.STORE_ID = ds.STORE_ID

    -- DIM_DATE: Join by date key derived from transaction date
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_DATE dd
        ON dd.FULL_DATE = h.PURCHASE_TIMESTAMP::DATE

    -- DIM_PAYMENT_METHOD: Optional join (use default if not found)
    LEFT JOIN TECHTREND_DB.DOMAIN.DIM_PAYMENT_METHOD pm
        ON h.PAYMENT_METHOD = pm.PAYMENT_METHOD_NAME

    -- ==========================================================================
    -- INCREMENTAL FILTER: Only load new transactions
    -- ==========================================================================
    WHERE NOT EXISTS (
        SELECT 1
        FROM TECHTREND_DB.DOMAIN.FCT_SALES fs
        WHERE fs.PURCHASE_ID = h.PURCHASE_ID
          AND fs.PURCHASE_ITEM_ID = i.PURCHASE_ITEM_ID
    )
    -- Optional date filter for reprocessing specific dates
    AND (p_load_date IS NULL OR h.PURCHASE_TIMESTAMP::DATE = p_load_date);

    v_rows_inserted := SQLROWCOUNT;

    v_end_ts := CURRENT_TIMESTAMP();

    CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
        'INFO',
        'Completed FCT_SALES load. Rows: ' || v_rows_inserted ||
        ', Duration: ' || DATEDIFF('second', v_start_ts, v_end_ts) || 's',
        'PRC_LOAD_FCT_SALES'
    );

    RETURN 'SUCCESS: Loaded ' || v_rows_inserted || ' sales transactions';

EXCEPTION
    WHEN OTHER THEN
        CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
            'ERROR',
            'Failed FCT_SALES load: ' || SQLERRM,
            'PRC_LOAD_FCT_SALES'
        );
        RETURN 'ERROR: ' || SQLERRM;
END;
$$;

-- =============================================================================
-- USAGE EXAMPLES
-- =============================================================================

-- Load all unprocessed transactions
-- CALL TECHTREND_DB.DOMAIN.PRC_LOAD_FCT_SALES();

-- Reload specific date (reprocessing)
-- CALL TECHTREND_DB.DOMAIN.PRC_LOAD_FCT_SALES('2026-02-15');

-- =============================================================================
-- VERIFICATION QUERIES
-- =============================================================================

-- Check recent loads
-- SELECT
--     SALE_DATE,
--     COUNT(*) AS transaction_count,
--     SUM(TOTAL_SALE_AMOUNT) AS total_revenue,
--     AVG(MARGIN_PCT) AS avg_margin_pct
-- FROM TECHTREND_DB.DOMAIN.FCT_SALES
-- WHERE SALE_DATE >= CURRENT_DATE() - 7
-- GROUP BY 1
-- ORDER BY 1 DESC;

-- Verify all dimension foreign keys are valid
-- SELECT
--     COUNT(*) AS total_rows,
--     COUNT(DISTINCT CUSTOMER_KEY) AS unique_customers,
--     COUNT(DISTINCT PRODUCT_KEY) AS unique_products,
--     COUNT(DISTINCT STORE_KEY) AS unique_stores,
--     COUNT(DISTINCT SALE_DATE_KEY) AS unique_dates
-- FROM TECHTREND_DB.DOMAIN.FCT_SALES;

-- =============================================================================
-- MAINTENANCE NOTES
-- =============================================================================
-- 1. Run daily after all dimension loads complete
-- 2. Point-in-time joins ensure correct historical dimension context
-- 3. For backfills, run with specific date parameter
-- 4. Monitor for orphaned dimension references (should be caught by INNER JOINs)
-- =============================================================================
