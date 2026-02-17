-- =============================================================================
-- VIEW: TECHTREND_DB.DOMAIN.VW_SALES_ANALYSIS
-- =============================================================================
-- Purpose:    Complete sales analytics view with all dimensional context
-- Layer:      03_DOMAIN (Analytics)
-- Pattern:    Business Intelligence View (Denormalized for BI tools)
-- Author:     Elliott Fairhall
-- Created:    2026-02-16
-- =============================================================================
-- Business Use Cases:
--   - Sales dashboards and reports
--   - Product performance analysis
--   - Customer purchase behavior
--   - Store performance comparison
--   - Time-series sales trends
-- =============================================================================
-- Performance:
--   - Joins 6 dimension tables + 1 fact table
--   - Fully denormalized for easy BI tool consumption
--   - Use WHERE clauses to filter (date range, store, category)
-- =============================================================================

CREATE OR REPLACE VIEW TECHTREND_DB.DOMAIN.VW_SALES_ANALYSIS AS
SELECT
    -- ==========================================================================
    -- Transaction Identifiers
    -- ==========================================================================
    F.SALES_KEY,
    F.PURCHASE_ID,
    F.PURCHASE_ITEM_ID,
    F.RECEIPT_NUMBER,
    F.TRANSACTION_TIMESTAMP,
    F.SALE_DATE,

    -- ==========================================================================
    -- Date Dimension Attributes
    -- ==========================================================================
    D.DATE_KEY AS SALE_DATE_KEY,
    D.FULL_DATE AS SALE_DATE_FULL,
    D.DAY_NAME AS SALE_DAY_NAME,
    D.WEEK_OF_YEAR AS SALE_WEEK,
    D.MONTH_NAME AS SALE_MONTH_NAME,
    D.MONTH_NUMBER AS SALE_MONTH,
    D.QUARTER_NUMBER AS SALE_QUARTER,
    D.YEAR_NUMBER AS SALE_YEAR,
    D.FISCAL_YEAR AS SALE_FISCAL_YEAR,
    D.FISCAL_QUARTER AS SALE_FISCAL_QUARTER,
    D.IS_WEEKEND AS SALE_IS_WEEKEND,
    D.IS_UK_BANK_HOLIDAY AS SALE_IS_BANK_HOLIDAY,

    -- ==========================================================================
    -- Customer Dimension Attributes
    -- ==========================================================================
    C.CUSTOMER_KEY,
    C.CUSTOMER_ID,
    C.CUSTOMER_NAME,
    C.EMAIL AS CUSTOMER_EMAIL,
    C.ADDRESS_CITY AS CUSTOMER_CITY,
    C.ADDRESS_REGION AS CUSTOMER_REGION,
    C.LOYALTY_MEMBER_FLAG AS CUSTOMER_IS_LOYALTY_MEMBER,
    C.LOYALTY_TIER AS CUSTOMER_LOYALTY_TIER,
    C.CUSTOMER_SEGMENT,
    C.LIFETIME_VALUE_BAND AS CUSTOMER_LTV_BAND,

    -- ==========================================================================
    -- Product Dimension Attributes
    -- ==========================================================================
    P.PRODUCT_KEY,
    P.PRODUCT_ID,
    P.PRODUCT_NAME,
    P.SKU AS PRODUCT_SKU,
    P.CATEGORY AS PRODUCT_CATEGORY,
    P.SUBCATEGORY AS PRODUCT_SUBCATEGORY,
    P.BRAND AS PRODUCT_BRAND,
    P.CURRENT_PRICE AS PRODUCT_LIST_PRICE,
    P.COST_PRICE AS PRODUCT_COST,

    -- ==========================================================================
    -- Store Dimension Attributes
    -- ==========================================================================
    S.STORE_KEY,
    S.STORE_ID,
    S.STORE_NAME,
    S.ADDRESS_CITY AS STORE_CITY,
    S.REGION AS STORE_REGION,
    S.STORE_TYPE,
    S.MANAGER_NAME AS STORE_MANAGER,

    -- ==========================================================================
    -- Payment Method Dimension
    -- ==========================================================================
    PM.PAYMENT_METHOD_KEY,
    PM.PAYMENT_METHOD_NAME,
    PM.PAYMENT_CATEGORY,

    -- ==========================================================================
    -- Transaction Flags Dimension
    -- ==========================================================================
    TF.TRANSACTION_FLAGS_KEY,
    TF.IS_ONLINE_ORDER,
    TF.IS_GIFT,
    TF.IS_DISCOUNT_APPLIED,

    -- ==========================================================================
    -- Sales Measures (Additive)
    -- ==========================================================================
    F.QUANTITY,
    F.UNIT_PRICE,
    F.GROSS_SALE_AMOUNT,
    F.DISCOUNT_AMOUNT,
    F.NET_SALE_AMOUNT,
    F.VAT_AMOUNT,
    F.TOTAL_SALE_AMOUNT AS TOTAL_REVENUE,
    F.COST_AMOUNT,
    F.GROSS_PROFIT,

    -- ==========================================================================
    -- Derived Metrics (Semi-Additive - Use AVG in aggregations)
    -- ==========================================================================
    F.MARGIN_PCT,
    F.DISCOUNT_PCT,

    -- ==========================================================================
    -- Transaction Flags
    -- ==========================================================================
    F.IS_RETURN,
    F.IS_WARRANTY_SOLD,
    F.IS_ONLINE_SALE

FROM TECHTREND_DB.DOMAIN.FCT_SALES AS F

-- Join all 6 dimensions
INNER JOIN TECHTREND_DB.DOMAIN.DIM_DATE AS D
    ON F.SALE_DATE_KEY = D.DATE_KEY

INNER JOIN TECHTREND_DB.DOMAIN.DIM_CUSTOMER AS C
    ON F.CUSTOMER_KEY = C.CUSTOMER_KEY

INNER JOIN TECHTREND_DB.DOMAIN.DIM_PRODUCT AS P
    ON F.PRODUCT_KEY = P.PRODUCT_KEY

INNER JOIN TECHTREND_DB.DOMAIN.DIM_STORE AS S
    ON F.STORE_KEY = S.STORE_KEY

INNER JOIN TECHTREND_DB.DOMAIN.DIM_PAYMENT_METHOD AS PM
    ON F.PAYMENT_METHOD_KEY = PM.PAYMENT_METHOD_KEY

INNER JOIN TECHTREND_DB.DOMAIN.DIM_TRANSACTION_FLAGS AS TF
    ON F.TRANSACTION_FLAGS_KEY = TF.TRANSACTION_FLAGS_KEY;

-- =============================================================================
-- USAGE EXAMPLES
-- =============================================================================

-- Example 1: Daily sales summary by store
-- SELECT
--     sale_date_full,
--     STORE_NAME,
--     store_region,
--     COUNT(DISTINCT PURCHASE_ID) AS transaction_count,
--     SUM(QUANTITY) AS units_sold,
--     SUM(total_revenue) AS revenue,
--     SUM(GROSS_PROFIT) AS profit,
--     AVG(MARGIN_PCT) AS avg_margin_pct
-- FROM TECHTREND_DB.DOMAIN.VW_SALES_ANALYSIS
-- WHERE sale_date_full >= DATEADD('day', -30, CURRENT_DATE())
-- GROUP BY 1, 2, 3
-- ORDER BY 1 DESC, 4 DESC;

-- Example 2: Product category performance
-- SELECT
--     product_category,
--     product_subcategory,
--     COUNT(DISTINCT SALES_KEY) AS line_items,
--     SUM(QUANTITY) AS units_sold,
--     SUM(total_revenue) AS revenue,
--     SUM(GROSS_PROFIT) AS profit,
--     AVG(MARGIN_PCT) AS avg_margin_pct
-- FROM TECHTREND_DB.DOMAIN.VW_SALES_ANALYSIS
-- WHERE sale_year = 2026 AND sale_month = 2
-- GROUP BY 1, 2
-- ORDER BY 5 DESC;

-- Example 3: Customer loyalty tier analysis
-- SELECT
--     customer_loyalty_tier,
--     COUNT(DISTINCT CUSTOMER_ID) AS customers,
--     SUM(total_revenue) AS revenue,
--     SUM(GROSS_PROFIT) AS profit,
--     AVG(total_revenue) AS avg_transaction_value
-- FROM TECHTREND_DB.DOMAIN.VW_SALES_ANALYSIS
-- WHERE sale_date_full >= DATEADD('month', -3, CURRENT_DATE())
--   AND customer_is_loyalty_member = TRUE
-- GROUP BY 1
-- ORDER BY 2 DESC;

-- Example 4: Weekend vs weekday sales
-- SELECT
--     CASE WHEN sale_is_weekend THEN 'Weekend' ELSE 'Weekday' END AS day_type,
--     COUNT(DISTINCT PURCHASE_ID) AS transactions,
--     SUM(total_revenue) AS revenue,
--     AVG(total_revenue) AS avg_transaction_value
-- FROM TECHTREND_DB.DOMAIN.VW_SALES_ANALYSIS
-- WHERE sale_date_full >= DATEADD('month', -1, CURRENT_DATE())
-- GROUP BY 1
-- ORDER BY 2 DESC;

-- =============================================================================
-- NOTES
-- =============================================================================
-- 1. This view joins all 6 dimensions - use filters to optimize performance
-- 2. For large date ranges, consider adding materialized aggregates
-- 3. BI tools should filter on sale_date_full or sale_date_key for partition pruning
-- 4. Semi-additive measures (MARGIN_PCT, DISCOUNT_PCT) should use AVG() not SUM()
-- =============================================================================
