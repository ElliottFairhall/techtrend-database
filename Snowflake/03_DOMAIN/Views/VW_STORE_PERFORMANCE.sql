-- =============================================================================
-- VIEW: TECHTREND_DB.DOMAIN.VW_STORE_PERFORMANCE
-- =============================================================================
-- Purpose:    Store-level KPIs and performance metrics
-- Layer:      03_DOMAIN (Analytics)
-- Pattern:    Operational Dashboard View (One row per store with metrics)
-- Author:     Elliott Fairhall
-- Created:    2026-02-16
-- =============================================================================
-- Business Use Cases:
--   - Store manager dashboards
--   - Regional performance comparison
--   - Resource allocation decisions
--   - Store ranking and benchmarking
-- =============================================================================

CREATE OR REPLACE VIEW TECHTREND_DB.DOMAIN.VW_STORE_PERFORMANCE AS
WITH STORE_SALES AS (
    SELECT
        S.STORE_KEY,
        -- Last 30 days metrics
        SUM(CASE WHEN D.FULL_DATE >= DATEADD('day', -30, CURRENT_DATE()) THEN F.TOTAL_SALE_AMOUNT ELSE 0 END)
            AS REVENUE_LAST_30_DAYS,
        SUM(CASE WHEN D.FULL_DATE >= DATEADD('day', -30, CURRENT_DATE()) THEN F.GROSS_PROFIT ELSE 0 END)
            AS PROFIT_LAST_30_DAYS,
        COUNT(DISTINCT CASE WHEN D.FULL_DATE >= DATEADD('day', -30, CURRENT_DATE()) THEN F.PURCHASE_ID END)
            AS TRANSACTIONS_LAST_30_DAYS,

        -- Last 7 days metrics
        SUM(CASE WHEN D.FULL_DATE >= DATEADD('day', -7, CURRENT_DATE()) THEN F.TOTAL_SALE_AMOUNT ELSE 0 END)
            AS REVENUE_LAST_7_DAYS,
        SUM(CASE WHEN D.FULL_DATE >= DATEADD('day', -7, CURRENT_DATE()) THEN F.GROSS_PROFIT ELSE 0 END)
            AS PROFIT_LAST_7_DAYS,

        -- Yesterday metrics
        SUM(CASE WHEN D.FULL_DATE = DATEADD('day', -1, CURRENT_DATE()) THEN F.TOTAL_SALE_AMOUNT ELSE 0 END)
            AS REVENUE_YESTERDAY,

        -- Lifetime metrics
        SUM(F.TOTAL_SALE_AMOUNT) AS REVENUE_LIFETIME,
        SUM(F.GROSS_PROFIT) AS PROFIT_LIFETIME,
        COUNT(DISTINCT F.PURCHASE_ID) AS TRANSACTIONS_LIFETIME,
        AVG(F.TOTAL_SALE_AMOUNT) AS AVG_TRANSACTION_VALUE,
        AVG(F.MARGIN_PCT) AS AVG_MARGIN_PCT
    FROM TECHTREND_DB.DOMAIN.FCT_SALES AS F
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_STORE AS S
        ON F.STORE_KEY = S.STORE_KEY
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_DATE AS D
        ON F.SALE_DATE_KEY = D.DATE_KEY
    GROUP BY S.STORE_KEY
),

STORE_STAFF AS (
    SELECT
        STORE_ID,
        COUNT(*) AS STAFF_COUNT,
        SUM(CASE WHEN IS_ACTIVE = TRUE THEN 1 ELSE 0 END) AS ACTIVE_STAFF_COUNT
    FROM TECHTREND_DB.DOMAIN.DIM_STAFF
    WHERE IS_CURRENT = TRUE
    GROUP BY STORE_ID
),

STORE_CUSTOMERS AS (
    SELECT
        S.STORE_KEY,
        COUNT(DISTINCT F.CUSTOMER_KEY) AS UNIQUE_CUSTOMERS_LIFETIME,
        COUNT(DISTINCT CASE WHEN D.FULL_DATE >= DATEADD('day', -30, CURRENT_DATE()) THEN F.CUSTOMER_KEY END)
            AS UNIQUE_CUSTOMERS_LAST_30_DAYS
    FROM TECHTREND_DB.DOMAIN.FCT_SALES AS F
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_STORE AS S
        ON F.STORE_KEY = S.STORE_KEY
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_DATE AS D
        ON F.SALE_DATE_KEY = D.DATE_KEY
    GROUP BY S.STORE_KEY
)

SELECT
    -- ==========================================================================
    -- Store Identification
    -- ==========================================================================
    S.STORE_KEY,
    S.STORE_ID,
    S.STORE_NAME,
    S.STORE_CODE,

    -- ==========================================================================
    -- Store Location
    -- ==========================================================================
    S.ADDRESS_CITY,
    S.REGION,
    S.STORE_TYPE,

    -- ==========================================================================
    -- Store Operations
    -- ==========================================================================
    S.MANAGER_NAME,
    S.OPENING_HOURS,
    S.STORE_SIZE_SQ_FT,
    S.IS_ACTIVE,
    S.OPENING_DATE,

    -- ==========================================================================
    -- Revenue Metrics
    -- ==========================================================================
    S.CLOSING_DATE,
    S.DW_INSERT_TS,
    S.DW_UPDATE_TS,
    COALESCE(ST.ACTIVE_STAFF_COUNT, 0) AS ACTIVE_STAFF_COUNT,

    -- ==========================================================================
    -- Profit Metrics
    -- ==========================================================================
    COALESCE(ST.STAFF_COUNT, 0) AS TOTAL_STAFF_COUNT,
    COALESCE(SS.REVENUE_YESTERDAY, 0) AS REVENUE_YESTERDAY,
    COALESCE(SS.REVENUE_LAST_7_DAYS, 0) AS REVENUE_LAST_7_DAYS,
    COALESCE(SS.REVENUE_LAST_30_DAYS, 0) AS REVENUE_LAST_30_DAYS,

    -- ==========================================================================
    -- Transaction Metrics
    -- ==========================================================================
    COALESCE(SS.REVENUE_LIFETIME, 0) AS REVENUE_LIFETIME,
    COALESCE(SS.PROFIT_LAST_7_DAYS, 0) AS PROFIT_LAST_7_DAYS,
    COALESCE(SS.PROFIT_LAST_30_DAYS, 0) AS PROFIT_LAST_30_DAYS,

    -- ==========================================================================
    -- Customer Metrics
    -- ==========================================================================
    COALESCE(SS.PROFIT_LIFETIME, 0) AS PROFIT_LIFETIME,
    COALESCE(SS.AVG_MARGIN_PCT, 0) AS AVG_MARGIN_PCT,

    -- ==========================================================================
    -- Productivity Metrics
    -- ==========================================================================
    COALESCE(SS.TRANSACTIONS_LAST_30_DAYS, 0) AS TRANSACTIONS_LAST_30_DAYS,

    COALESCE(SS.TRANSACTIONS_LIFETIME, 0) AS TRANSACTIONS_LIFETIME,

    -- ==========================================================================
    -- Store Status
    -- ==========================================================================
    COALESCE(SS.AVG_TRANSACTION_VALUE, 0) AS AVG_TRANSACTION_VALUE,
    COALESCE(SC.UNIQUE_CUSTOMERS_LAST_30_DAYS, 0) AS UNIQUE_CUSTOMERS_LAST_30_DAYS,
    COALESCE(SC.UNIQUE_CUSTOMERS_LIFETIME, 0) AS UNIQUE_CUSTOMERS_LIFETIME,

    -- ==========================================================================
    -- Ranking (Within Region)
    -- ==========================================================================
    CASE WHEN COALESCE(ST.ACTIVE_STAFF_COUNT, 0) > 0
        THEN COALESCE(SS.REVENUE_LAST_30_DAYS, 0) / ST.ACTIVE_STAFF_COUNT
        ELSE 0
    END AS REVENUE_PER_STAFF_LAST_30_DAYS,
    CASE WHEN COALESCE(S.STORE_SIZE_SQ_FT, 0) > 0
        THEN COALESCE(SS.REVENUE_LAST_30_DAYS, 0) / S.STORE_SIZE_SQ_FT
        ELSE 0
    END AS REVENUE_PER_SQ_FT_LAST_30_DAYS,

    -- ==========================================================================
    -- Audit
    -- ==========================================================================
    ROW_NUMBER() OVER (PARTITION BY S.REGION ORDER BY SS.REVENUE_LAST_30_DAYS DESC) AS REGION_REVENUE_RANK,
    ROW_NUMBER() OVER (PARTITION BY S.REGION ORDER BY SS.PROFIT_LAST_30_DAYS DESC) AS REGION_PROFIT_RANK

FROM TECHTREND_DB.DOMAIN.DIM_STORE AS S
LEFT JOIN STORE_SALES AS SS
    ON S.STORE_KEY = SS.STORE_KEY
LEFT JOIN STORE_STAFF AS ST
    ON S.STORE_ID = ST.STORE_ID
LEFT JOIN STORE_CUSTOMERS AS SC
    ON S.STORE_KEY = SC.STORE_KEY;

-- =============================================================================
-- USAGE EXAMPLES
-- =============================================================================

-- Example 1: Top performing stores (last 30 days)
-- SELECT
--     STORE_NAME,
--     REGION,
--     revenue_last_30_days,
--     profit_last_30_days,
--     transactions_last_30_days,
--     avg_margin_pct,
--     region_revenue_rank
-- FROM TECHTREND_DB.DOMAIN.VW_STORE_PERFORMANCE
-- WHERE IS_ACTIVE = TRUE
-- ORDER BY revenue_last_30_days DESC
-- LIMIT 10;

-- Example 2: Store productivity analysis
-- SELECT
--     STORE_NAME,
--     REGION,
--     active_staff_count,
--     STORE_SIZE_SQ_FT,
--     revenue_last_30_days,
--     revenue_per_staff_last_30_days,
--     revenue_per_sq_ft_last_30_days
-- FROM TECHTREND_DB.DOMAIN.VW_STORE_PERFORMANCE
-- WHERE IS_ACTIVE = TRUE
-- ORDER BY revenue_per_staff_last_30_days DESC;

-- Example 3: Regional performance comparison
-- SELECT
--     REGION,
--     COUNT(*) AS store_count,
--     SUM(revenue_last_30_days) AS total_revenue,
--     AVG(revenue_last_30_days) AS avg_revenue_per_store,
--     AVG(avg_margin_pct) AS avg_margin_pct
-- FROM TECHTREND_DB.DOMAIN.VW_STORE_PERFORMANCE
-- WHERE IS_ACTIVE = TRUE
-- GROUP BY REGION
-- ORDER BY total_revenue DESC;

-- =============================================================================
-- NOTES
-- =============================================================================
-- 1. Metrics refresh with each FCT_SALES load
-- 2. "Last 30 days" is rolling window, not calendar month
-- 3. Consider materializing for real-time dashboard requirements
-- =============================================================================
