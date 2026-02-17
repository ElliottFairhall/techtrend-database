-- =============================================================================
-- VIEW: TECHTREND_DB.DOMAIN.VW_CUSTOMER_360
-- =============================================================================
-- Purpose:    Complete customer profile with purchase history and metrics
-- Layer:      03_DOMAIN (Analytics)
-- Pattern:    Customer 360 View (One row per customer with aggregated metrics)
-- Author:     Elliott Fairhall
-- Created:    2026-02-16
-- =============================================================================
-- Business Use Cases:
--   - Customer service lookup
--   - Customer segmentation analysis
--   - RFM (Recency, Frequency, Monetary) reporting
--   - Loyalty program management
--   - Marketing campaign targeting
-- =============================================================================

CREATE OR REPLACE VIEW TECHTREND_DB.DOMAIN.VW_CUSTOMER_360 AS
WITH CUSTOMER_SALES AS (
    SELECT
        C.CUSTOMER_KEY,
        COUNT(DISTINCT F.PURCHASE_ID) AS PURCHASE_COUNT,
        SUM(F.TOTAL_SALE_AMOUNT) AS LIFETIME_REVENUE,
        SUM(F.GROSS_PROFIT) AS LIFETIME_PROFIT,
        AVG(F.TOTAL_SALE_AMOUNT) AS AVG_TRANSACTION_VALUE,
        MAX(D.FULL_DATE) AS LAST_PURCHASE_DATE,
        MIN(D.FULL_DATE) AS FIRST_PURCHASE_DATE,
        DATEDIFF('day', MAX(D.FULL_DATE), CURRENT_DATE()) AS DAYS_SINCE_LAST_PURCHASE,
        COUNT(DISTINCT D.YEAR_NUMBER) AS YEARS_ACTIVE
    FROM TECHTREND_DB.DOMAIN.FCT_SALES AS F
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_CUSTOMER AS C
        ON F.CUSTOMER_KEY = C.CUSTOMER_KEY
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_DATE AS D
        ON F.SALE_DATE_KEY = D.DATE_KEY
    GROUP BY C.CUSTOMER_KEY
),

CUSTOMER_CATEGORIES AS (
    SELECT
        C.CUSTOMER_KEY,
        P.CATEGORY AS FAVOURITE_CATEGORY,
        SUM(F.TOTAL_SALE_AMOUNT) AS CATEGORY_SPEND,
        ROW_NUMBER() OVER (PARTITION BY C.CUSTOMER_KEY ORDER BY SUM(F.TOTAL_SALE_AMOUNT) DESC) AS CATEGORY_RANK
    FROM TECHTREND_DB.DOMAIN.FCT_SALES AS F
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_CUSTOMER AS C
        ON F.CUSTOMER_KEY = C.CUSTOMER_KEY
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_PRODUCT AS P
        ON F.PRODUCT_KEY = P.PRODUCT_KEY
    GROUP BY C.CUSTOMER_KEY, P.CATEGORY
),

CUSTOMER_LOYALTY AS (
    SELECT
        CUSTOMER_KEY,
        SUM(CASE WHEN TRANSACTION_TYPE = 'EARN' THEN POINTS_AMOUNT ELSE 0 END) AS TOTAL_POINTS_EARNED,
        SUM(CASE WHEN TRANSACTION_TYPE = 'REDEEM' THEN ABS(POINTS_AMOUNT) ELSE 0 END) AS TOTAL_POINTS_REDEEMED,
        MAX(RUNNING_BALANCE) AS CURRENT_POINTS_BALANCE
    FROM TECHTREND_DB.DOMAIN.FCT_LOYALTY
    GROUP BY CUSTOMER_KEY
)

SELECT
    -- ==========================================================================
    -- Customer Identification
    -- ==========================================================================
    C.CUSTOMER_KEY,
    C.CUSTOMER_ID,
    C.CUSTOMER_NAME,
    C.EMAIL,
    C.PHONE,

    -- ==========================================================================
    -- Customer Location
    -- ==========================================================================
    C.ADDRESS_STREET,
    C.ADDRESS_CITY,
    C.ADDRESS_COUNTY,
    C.ADDRESS_POSTCODE,
    C.ADDRESS_REGION,

    -- ==========================================================================
    -- Customer Segmentation
    -- ==========================================================================
    C.CUSTOMER_SEGMENT,
    C.LIFETIME_VALUE_BAND,
    C.PURCHASE_FREQUENCY,

    -- ==========================================================================
    -- Loyalty Program
    -- ==========================================================================
    C.LOYALTY_MEMBER_FLAG,
    C.LOYALTY_TIER,
    C.LOYALTY_ENROLMENT_DATE,
    S.FIRST_PURCHASE_DATE,
    S.LAST_PURCHASE_DATE,
    CC.FAVOURITE_CATEGORY,

    -- ==========================================================================
    -- Purchase History (Lifetime)
    -- ==========================================================================
    CC.CATEGORY_SPEND AS FAVOURITE_CATEGORY_SPEND,
    C.IS_ACTIVE AS CUSTOMER_IS_ACTIVE,
    C.GDPR_CONSENT_FLAG,
    C.GDPR_CONSENT_DATE,

    -- ==========================================================================
    -- Recency & Activity
    -- ==========================================================================
    C.DW_INSERT_TS,
    C.DW_UPDATE_TS,
    COALESCE(L.CURRENT_POINTS_BALANCE, 0) AS LOYALTY_POINTS_BALANCE,
    COALESCE(L.TOTAL_POINTS_EARNED, 0) AS LOYALTY_POINTS_EARNED_LIFETIME,

    -- RFM Score Components
    COALESCE(L.TOTAL_POINTS_REDEEMED, 0) AS LOYALTY_POINTS_REDEEMED_LIFETIME,

    COALESCE(S.PURCHASE_COUNT, 0) AS LIFETIME_PURCHASE_COUNT,

    COALESCE(S.LIFETIME_REVENUE, 0) AS LIFETIME_REVENUE,

    -- ==========================================================================
    -- Customer Preferences
    -- ==========================================================================
    COALESCE(S.LIFETIME_PROFIT, 0) AS LIFETIME_PROFIT,
    COALESCE(S.AVG_TRANSACTION_VALUE, 0) AS AVG_TRANSACTION_VALUE,

    -- ==========================================================================
    -- Customer Status
    -- ==========================================================================
    COALESCE(S.DAYS_SINCE_LAST_PURCHASE, 9999) AS DAYS_SINCE_LAST_PURCHASE,
    COALESCE(S.YEARS_ACTIVE, 0) AS YEARS_ACTIVE,
    CASE
        WHEN S.DAYS_SINCE_LAST_PURCHASE <= 30 THEN 5
        WHEN S.DAYS_SINCE_LAST_PURCHASE <= 60 THEN 4
        WHEN S.DAYS_SINCE_LAST_PURCHASE <= 90 THEN 3
        WHEN S.DAYS_SINCE_LAST_PURCHASE <= 180 THEN 2
        ELSE 1
    END AS RECENCY_SCORE,

    -- ==========================================================================
    -- Customer Lifecycle Stage
    -- ==========================================================================
    CASE
        WHEN S.PURCHASE_COUNT >= 20 THEN 5
        WHEN S.PURCHASE_COUNT >= 10 THEN 4
        WHEN S.PURCHASE_COUNT >= 5 THEN 3
        WHEN S.PURCHASE_COUNT >= 2 THEN 2
        ELSE 1
    END AS FREQUENCY_SCORE,

    -- ==========================================================================
    -- Audit
    -- ==========================================================================
    CASE
        WHEN S.LIFETIME_REVENUE >= 5000 THEN 5
        WHEN S.LIFETIME_REVENUE >= 2000 THEN 4
        WHEN S.LIFETIME_REVENUE >= 1000 THEN 3
        WHEN S.LIFETIME_REVENUE >= 500 THEN 2
        ELSE 1
    END AS MONETARY_SCORE,
    CASE
        WHEN S.PURCHASE_COUNT IS NULL THEN 'Prospect'
        WHEN S.PURCHASE_COUNT = 1 AND S.DAYS_SINCE_LAST_PURCHASE <= 30 THEN 'New Customer'
        WHEN S.PURCHASE_COUNT >= 2 AND S.DAYS_SINCE_LAST_PURCHASE <= 60 THEN 'Active'
        WHEN S.DAYS_SINCE_LAST_PURCHASE BETWEEN 61 AND 180 THEN 'At Risk'
        WHEN S.DAYS_SINCE_LAST_PURCHASE > 180 THEN 'Churned'
        ELSE 'Unknown'
    END AS LIFECYCLE_STAGE

FROM TECHTREND_DB.DOMAIN.DIM_CUSTOMER AS C
LEFT JOIN CUSTOMER_SALES AS S
    ON C.CUSTOMER_KEY = S.CUSTOMER_KEY
LEFT JOIN CUSTOMER_CATEGORIES AS CC
    ON C.CUSTOMER_KEY = CC.CUSTOMER_KEY
   AND CC.CATEGORY_RANK = 1  -- Get favourite category only
LEFT JOIN CUSTOMER_LOYALTY AS L
    ON C.CUSTOMER_KEY = L.CUSTOMER_KEY

WHERE C.IS_CURRENT = TRUE;  -- Current version of customer only

-- =============================================================================
-- USAGE EXAMPLES
-- =============================================================================

-- Example 1: High-value active customers for VIP campaign
-- SELECT
--     CUSTOMER_NAME,
--     EMAIL,
--     lifetime_revenue,
--     lifetime_purchase_count,
--     days_since_last_purchase,
--     loyalty_tier,
--     recency_score,
--     frequency_score,
--     monetary_score
-- FROM TECHTREND_DB.DOMAIN.VW_CUSTOMER_360
-- WHERE lifecycle_stage = 'Active'
--   AND lifetime_revenue >= 2000
--   AND GDPR_CONSENT_FLAG = TRUE
-- ORDER BY lifetime_revenue DESC
-- LIMIT 100;

-- Example 2: At-risk customers for win-back campaign
-- SELECT
--     CUSTOMER_NAME,
--     EMAIL,
--     last_purchase_date,
--     days_since_last_purchase,
--     lifetime_revenue,
--     favourite_category
-- FROM TECHTREND_DB.DOMAIN.VW_CUSTOMER_360
-- WHERE lifecycle_stage = 'At Risk'
--   AND lifetime_revenue >= 500
--   AND GDPR_CONSENT_FLAG = TRUE
-- ORDER BY lifetime_revenue DESC;

-- Example 3: RFM Segmentation
-- SELECT
--     recency_score,
--     frequency_score,
--     monetary_score,
--     COUNT(*) AS customer_count,
--     AVG(lifetime_revenue) AS avg_ltv,
--     AVG(days_since_last_purchase) AS avg_days_since_last
-- FROM TECHTREND_DB.DOMAIN.VW_CUSTOMER_360
-- WHERE customer_is_active = TRUE
-- GROUP BY 1, 2, 3
-- ORDER BY 1 DESC, 2 DESC, 3 DESC;

-- Example 4: Loyalty program performance by tier
-- SELECT
--     loyalty_tier,
--     COUNT(*) AS members,
--     AVG(lifetime_revenue) AS avg_revenue,
--     AVG(lifetime_purchase_count) AS avg_purchases,
--     AVG(loyalty_points_balance) AS avg_points_balance
-- FROM TECHTREND_DB.DOMAIN.VW_CUSTOMER_360
-- WHERE LOYALTY_MEMBER_FLAG = TRUE
-- GROUP BY 1
-- ORDER BY 2 DESC;

-- =============================================================================
-- NOTES
-- =============================================================================
-- 1. This view calculates metrics across entire purchase history
-- 2. RFM scores (Recency, Frequency, Monetary) range from 1-5 (5 = best)
-- 3. Lifecycle stages help target marketing campaigns appropriately
-- 4. Consider materializing this view for large customer bases (> 100K)
-- =============================================================================
