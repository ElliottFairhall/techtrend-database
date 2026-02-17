-- =============================================================================
-- VIEW: TECHTREND_DB.DOMAIN.VW_PRODUCT_PERFORMANCE
-- =============================================================================
-- Purpose:    Product-level sales and margin analysis
-- Layer:      03_DOMAIN (Analytics)
-- Pattern:    Product Analytics View (One row per current product with metrics)
-- Author:     Elliott Fairhall
-- Created:    2026-02-16
-- =============================================================================
-- Business Use Cases:
--   - Product merchandising decisions
--   - Pricing strategy analysis
--   - Inventory optimization
--   - Category performance monitoring
--   - Best/worst sellers identification
-- =============================================================================

CREATE OR REPLACE VIEW TECHTREND_DB.DOMAIN.VW_PRODUCT_PERFORMANCE AS
WITH PRODUCT_SALES AS (
    SELECT
        P.PRODUCT_KEY,
        -- Last 30 days
        COUNT(DISTINCT CASE WHEN D.FULL_DATE >= DATEADD('day', -30, CURRENT_DATE()) THEN F.SALES_KEY END)
            AS SALES_COUNT_LAST_30_DAYS,
        SUM(CASE WHEN D.FULL_DATE >= DATEADD('day', -30, CURRENT_DATE()) THEN F.QUANTITY ELSE 0 END)
            AS UNITS_SOLD_LAST_30_DAYS,
        SUM(CASE WHEN D.FULL_DATE >= DATEADD('day', -30, CURRENT_DATE()) THEN F.TOTAL_SALE_AMOUNT ELSE 0 END)
            AS REVENUE_LAST_30_DAYS,
        SUM(CASE WHEN D.FULL_DATE >= DATEADD('day', -30, CURRENT_DATE()) THEN F.GROSS_PROFIT ELSE 0 END)
            AS PROFIT_LAST_30_DAYS,

        -- Lifetime
        COUNT(DISTINCT F.SALES_KEY) AS SALES_COUNT_LIFETIME,
        SUM(F.QUANTITY) AS UNITS_SOLD_LIFETIME,
        SUM(F.TOTAL_SALE_AMOUNT) AS REVENUE_LIFETIME,
        SUM(F.GROSS_PROFIT) AS PROFIT_LIFETIME,
        AVG(F.MARGIN_PCT) AS AVG_MARGIN_PCT,
        MIN(D.FULL_DATE) AS FIRST_SALE_DATE,
        MAX(D.FULL_DATE) AS LAST_SALE_DATE,
        COUNT(DISTINCT F.CUSTOMER_KEY) AS UNIQUE_CUSTOMERS_LIFETIME
    FROM TECHTREND_DB.DOMAIN.FCT_SALES AS F
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_PRODUCT AS P
        ON F.PRODUCT_KEY = P.PRODUCT_KEY
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_DATE AS D
        ON F.SALE_DATE_KEY = D.DATE_KEY
    GROUP BY P.PRODUCT_KEY
)

SELECT
    -- ==========================================================================
    -- Product Identification
    -- ==========================================================================
    P.PRODUCT_KEY,
    P.PRODUCT_ID,
    P.PRODUCT_NAME,
    P.SKU,

    -- ==========================================================================
    -- Product Classification
    -- ==========================================================================
    P.CATEGORY,
    P.SUBCATEGORY,
    P.BRAND,

    -- ==========================================================================
    -- Pricing & Margin
    -- ==========================================================================
    P.CURRENT_PRICE,
    P.COST_PRICE,
    PS.FIRST_SALE_DATE,
    PS.LAST_SALE_DATE,

    -- ==========================================================================
    -- Sales Metrics (Last 30 Days)
    -- ==========================================================================
    P.WARRANTY_MONTHS,
    P.IS_ACTIVE,
    P.DW_INSERT_TS,
    P.DW_UPDATE_TS,

    -- ==========================================================================
    -- Sales Metrics (Lifetime)
    -- ==========================================================================
    (P.CURRENT_PRICE - P.COST_PRICE) AS CURRENT_MARGIN,
    CASE WHEN P.CURRENT_PRICE > 0
        THEN ((P.CURRENT_PRICE - P.COST_PRICE) / P.CURRENT_PRICE) * 100
        ELSE 0
    END AS CURRENT_MARGIN_PCT,
    COALESCE(PS.SALES_COUNT_LAST_30_DAYS, 0) AS SALES_COUNT_LAST_30_DAYS,
    COALESCE(PS.UNITS_SOLD_LAST_30_DAYS, 0) AS UNITS_SOLD_LAST_30_DAYS,
    COALESCE(PS.REVENUE_LAST_30_DAYS, 0) AS REVENUE_LAST_30_DAYS,

    -- ==========================================================================
    -- Customer Metrics
    -- ==========================================================================
    COALESCE(PS.PROFIT_LAST_30_DAYS, 0) AS PROFIT_LAST_30_DAYS,

    -- ==========================================================================
    -- Product Lifecycle
    -- ==========================================================================
    COALESCE(PS.SALES_COUNT_LIFETIME, 0) AS SALES_COUNT_LIFETIME,
    COALESCE(PS.UNITS_SOLD_LIFETIME, 0) AS UNITS_SOLD_LIFETIME,
    COALESCE(PS.REVENUE_LIFETIME, 0) AS REVENUE_LIFETIME,

    COALESCE(PS.PROFIT_LIFETIME, 0) AS PROFIT_LIFETIME,

    -- ==========================================================================
    -- Product Attributes
    -- ==========================================================================
    COALESCE(PS.AVG_MARGIN_PCT, 0) AS AVG_MARGIN_PCT_REALIZED,
    COALESCE(PS.UNIQUE_CUSTOMERS_LIFETIME, 0) AS UNIQUE_CUSTOMERS_LIFETIME,

    -- ==========================================================================
    -- Category Rankings (by Revenue Last 30 Days)
    -- ==========================================================================
    DATEDIFF('day', PS.LAST_SALE_DATE, CURRENT_DATE()) AS DAYS_SINCE_LAST_SALE,

    CASE
        WHEN PS.SALES_COUNT_LIFETIME IS NULL THEN 'Never Sold'
        WHEN PS.SALES_COUNT_LAST_30_DAYS >= 10 THEN 'Best Seller'
        WHEN PS.SALES_COUNT_LAST_30_DAYS >= 3 THEN 'Active'
        WHEN DATEDIFF('day', PS.LAST_SALE_DATE, CURRENT_DATE()) <= 60 THEN 'Slow Moving'
        WHEN DATEDIFF('day', PS.LAST_SALE_DATE, CURRENT_DATE()) > 60 THEN 'Dead Stock'
        ELSE 'Unknown'
    END AS PRODUCT_VELOCITY,

    -- ==========================================================================
    -- Audit
    -- ==========================================================================
    ROW_NUMBER() OVER (
        PARTITION BY P.CATEGORY
        ORDER BY PS.REVENUE_LAST_30_DAYS DESC
    ) AS CATEGORY_REVENUE_RANK,
    ROW_NUMBER() OVER (
        PARTITION BY P.CATEGORY
        ORDER BY PS.PROFIT_LAST_30_DAYS DESC
    ) AS CATEGORY_PROFIT_RANK

FROM TECHTREND_DB.DOMAIN.DIM_PRODUCT AS P
LEFT JOIN PRODUCT_SALES AS PS
    ON P.PRODUCT_KEY = PS.PRODUCT_KEY

WHERE P.IS_CURRENT = TRUE;  -- Current version only

-- =============================================================================
-- USAGE EXAMPLES
-- =============================================================================

-- Example 1: Top 20 products by revenue (last 30 days)
-- SELECT
--     PRODUCT_NAME,
--     CATEGORY,
--     BRAND,
--     revenue_last_30_days,
--     units_sold_last_30_days,
--     profit_last_30_days,
--     avg_margin_pct_realized,
--     product_velocity
-- FROM TECHTREND_DB.DOMAIN.VW_PRODUCT_PERFORMANCE
-- WHERE IS_ACTIVE = TRUE
-- ORDER BY revenue_last_30_days DESC
-- LIMIT 20;

-- Example 2: Dead stock identification
-- SELECT
--     PRODUCT_NAME,
--     CATEGORY,
--     last_sale_date,
--     days_since_last_sale,
--     units_sold_lifetime,
--     CURRENT_PRICE AS current_price
-- FROM TECHTREND_DB.DOMAIN.VW_PRODUCT_PERFORMANCE
-- WHERE product_velocity = 'Dead Stock'
--   AND IS_ACTIVE = TRUE
-- ORDER BY days_since_last_sale DESC;

-- Example 3: Category performance summary
-- SELECT
--     CATEGORY,
--     COUNT(*) AS product_count,
--     SUM(revenue_last_30_days) AS category_revenue,
--     AVG(avg_margin_pct_realized) AS avg_margin_pct,
--     SUM(units_sold_last_30_days) AS units_sold
-- FROM TECHTREND_DB.DOMAIN.VW_PRODUCT_PERFORMANCE
-- WHERE IS_ACTIVE = TRUE
-- GROUP BY CATEGORY
-- ORDER BY category_revenue DESC;

-- Example 4: Low margin products needing price review
-- SELECT
--     PRODUCT_NAME,
--     CATEGORY,
--     CURRENT_PRICE,
--     COST_PRICE,
--     current_margin_pct,
--     units_sold_last_30_days,
--     revenue_last_30_days
-- FROM TECHTREND_DB.DOMAIN.VW_PRODUCT_PERFORMANCE
-- WHERE current_margin_pct < 20
--   AND IS_ACTIVE = TRUE
--   AND units_sold_last_30_days > 0
-- ORDER BY revenue_last_30_days DESC;

-- =============================================================================
-- NOTES
-- =============================================================================
-- 1. Product velocity categories help identify pricing/clearance opportunities
-- 2. "Never Sold" products may be new inventory or data quality issues
-- 3. Consider price optimization for "Dead Stock" items
-- 4. Monitor "Best Seller" inventory levels closely
-- =============================================================================
