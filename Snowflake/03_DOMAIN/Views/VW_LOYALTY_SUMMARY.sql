-- =============================================================================
-- VIEW: TECHTREND_DB.DOMAIN.VW_LOYALTY_SUMMARY
-- =============================================================================
-- Purpose:    Loyalty program performance metrics and member analysis
-- Layer:      03_DOMAIN (Analytics)
-- Pattern:    Loyalty Analytics View (One row per loyalty member with metrics)
-- Author:     Elliott Fairhall
-- Created:    2026-02-16
-- =============================================================================
-- Business Use Cases:
--   - Loyalty program ROI analysis
--   - Member engagement tracking
--   - Redemption rate monitoring
--   - Tier progression analysis
--   - Points liability forecasting
-- =============================================================================

CREATE OR REPLACE VIEW TECHTREND_DB.DOMAIN.VW_LOYALTY_SUMMARY AS
WITH LOYALTY_ACTIVITY AS (
    SELECT
        CUSTOMER_KEY,
        -- Points activity
        SUM(CASE WHEN TRANSACTION_TYPE = 'EARN' THEN POINTS_AMOUNT ELSE 0 END) AS POINTS_EARNED_LIFETIME,
        SUM(CASE WHEN TRANSACTION_TYPE = 'REDEEM' THEN ABS(POINTS_AMOUNT) ELSE 0 END) AS POINTS_REDEEMED_LIFETIME,
        SUM(CASE WHEN TRANSACTION_TYPE = 'EXPIRE' THEN ABS(POINTS_AMOUNT) ELSE 0 END) AS POINTS_EXPIRED_LIFETIME,
        MAX(RUNNING_BALANCE) AS CURRENT_POINTS_BALANCE,

        -- Last 30 days activity
        SUM(CASE WHEN TRANSACTION_TYPE = 'EARN' AND TRANSACTION_DATE >= DATEADD('day', -30, CURRENT_DATE())
            THEN POINTS_AMOUNT ELSE 0 END) AS POINTS_EARNED_LAST_30_DAYS,
        SUM(CASE WHEN TRANSACTION_TYPE = 'REDEEM' AND TRANSACTION_DATE >= DATEADD('day', -30, CURRENT_DATE())
            THEN ABS(POINTS_AMOUNT) ELSE 0 END) AS POINTS_REDEEMED_LAST_30_DAYS,

        -- Transaction counts
        COUNT(CASE WHEN TRANSACTION_TYPE = 'EARN' THEN 1 END) AS EARN_TRANSACTIONS_LIFETIME,
        COUNT(CASE WHEN TRANSACTION_TYPE = 'REDEEM' THEN 1 END) AS REDEEM_TRANSACTIONS_LIFETIME,

        -- Dates
        MIN(TRANSACTION_DATE) AS FIRST_TRANSACTION_DATE,
        MAX(TRANSACTION_DATE) AS LAST_TRANSACTION_DATE,
        MAX(CASE WHEN TRANSACTION_TYPE = 'EARN' THEN TRANSACTION_DATE END) AS LAST_EARN_DATE,
        MAX(CASE WHEN TRANSACTION_TYPE = 'REDEEM' THEN TRANSACTION_DATE END) AS LAST_REDEEM_DATE

    FROM TECHTREND_DB.DOMAIN.FCT_LOYALTY
    WHERE IS_VOIDED = FALSE
    GROUP BY CUSTOMER_KEY
),

PURCHASE_LINK AS (
    SELECT
        C.CUSTOMER_KEY,
        SUM(F.TOTAL_SALE_AMOUNT) AS REVENUE_LIFETIME_AS_MEMBER,
        COUNT(DISTINCT F.PURCHASE_ID) AS PURCHASES_LIFETIME_AS_MEMBER
    FROM TECHTREND_DB.DOMAIN.FCT_SALES AS F
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_CUSTOMER AS C
        ON F.CUSTOMER_KEY = C.CUSTOMER_KEY
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_DATE AS D
        ON F.SALE_DATE_KEY = D.DATE_KEY
    WHERE C.LOYALTY_MEMBER_FLAG = TRUE
      AND D.FULL_DATE >= C.LOYALTY_ENROLMENT_DATE
    GROUP BY C.CUSTOMER_KEY
)

SELECT
    -- ==========================================================================
    -- Customer Identification
    -- ==========================================================================
    C.CUSTOMER_KEY,
    C.CUSTOMER_ID,
    C.CUSTOMER_NAME,
    C.EMAIL,

    -- ==========================================================================
    -- Loyalty Program Status
    -- ==========================================================================
    C.LOYALTY_MEMBER_FLAG,
    C.LOYALTY_TIER,
    C.LOYALTY_ENROLMENT_DATE,
    LA.FIRST_TRANSACTION_DATE AS LOYALTY_FIRST_ACTIVITY_DATE,
    LA.LAST_TRANSACTION_DATE AS LOYALTY_LAST_ACTIVITY_DATE,

    -- ==========================================================================
    -- Points Metrics (Lifetime)
    -- ==========================================================================
    LA.LAST_EARN_DATE,
    LA.LAST_REDEEM_DATE,
    C.IS_ACTIVE,
    C.GDPR_CONSENT_FLAG,

    -- Points value (1 point = £0.01)
    C.DW_INSERT_TS,
    C.DW_UPDATE_TS,
    DATEDIFF('day', C.LOYALTY_ENROLMENT_DATE, CURRENT_DATE()) AS DAYS_AS_MEMBER,

    -- ==========================================================================
    -- Points Metrics (Last 30 Days)
    -- ==========================================================================
    DATEDIFF('month', C.LOYALTY_ENROLMENT_DATE, CURRENT_DATE()) AS MONTHS_AS_MEMBER,
    COALESCE(LA.CURRENT_POINTS_BALANCE, 0) AS CURRENT_POINTS_BALANCE,

    -- ==========================================================================
    -- Activity Metrics
    -- ==========================================================================
    COALESCE(LA.POINTS_EARNED_LIFETIME, 0) AS POINTS_EARNED_LIFETIME,
    COALESCE(LA.POINTS_REDEEMED_LIFETIME, 0) AS POINTS_REDEEMED_LIFETIME,
    COALESCE(LA.POINTS_EXPIRED_LIFETIME, 0) AS POINTS_EXPIRED_LIFETIME,
    COALESCE(LA.CURRENT_POINTS_BALANCE, 0) * 0.01 AS CURRENT_POINTS_VALUE_GBP,
    COALESCE(LA.POINTS_EARNED_LIFETIME, 0) * 0.01 AS POINTS_EARNED_VALUE_GBP,
    COALESCE(LA.POINTS_REDEEMED_LIFETIME, 0) * 0.01 AS POINTS_REDEEMED_VALUE_GBP,

    -- ==========================================================================
    -- Engagement Metrics
    -- ==========================================================================
    COALESCE(LA.POINTS_EARNED_LAST_30_DAYS, 0) AS POINTS_EARNED_LAST_30_DAYS,

    COALESCE(LA.POINTS_REDEEMED_LAST_30_DAYS, 0) AS POINTS_REDEEMED_LAST_30_DAYS,

    -- ==========================================================================
    -- Revenue & Purchase Metrics (Since Enrolment)
    -- ==========================================================================
    COALESCE(LA.EARN_TRANSACTIONS_LIFETIME, 0) AS EARN_TRANSACTIONS_LIFETIME,
    COALESCE(LA.REDEEM_TRANSACTIONS_LIFETIME, 0) AS REDEEM_TRANSACTIONS_LIFETIME,

    CASE
        WHEN LA.POINTS_EARNED_LIFETIME > 0
        THEN (LA.POINTS_REDEEMED_LIFETIME::FLOAT / LA.POINTS_EARNED_LIFETIME) * 100
        ELSE 0
    END AS REDEMPTION_RATE_PCT,

    -- ==========================================================================
    -- Program ROI Indicators
    -- ==========================================================================
    -- Value given back to customer (redemptions + expirations)
    CASE
        WHEN LA.LAST_EARN_DATE IS NULL THEN 'Never Earned'
        WHEN LA.LAST_EARN_DATE >= DATEADD('day', -30, CURRENT_DATE()) THEN 'Active'
        WHEN LA.LAST_EARN_DATE >= DATEADD('day', -90, CURRENT_DATE()) THEN 'Moderate'
        WHEN LA.LAST_EARN_DATE >= DATEADD('day', -180, CURRENT_DATE()) THEN 'Lapsed'
        ELSE 'Dormant'
    END AS LOYALTY_ENGAGEMENT_STATUS,

    -- Breakage rate (points that expired / points earned)
    COALESCE(PL.REVENUE_LIFETIME_AS_MEMBER, 0) AS REVENUE_SINCE_ENROLMENT,

    -- ==========================================================================
    -- Customer Status
    -- ==========================================================================
    COALESCE(PL.PURCHASES_LIFETIME_AS_MEMBER, 0) AS PURCHASES_SINCE_ENROLMENT,
    CASE WHEN COALESCE(PL.PURCHASES_LIFETIME_AS_MEMBER, 0) > 0
        THEN COALESCE(PL.REVENUE_LIFETIME_AS_MEMBER, 0) / PL.PURCHASES_LIFETIME_AS_MEMBER
        ELSE 0
    END AS AVG_PURCHASE_VALUE_AS_MEMBER,

    -- ==========================================================================
    -- Audit
    -- ==========================================================================
    (COALESCE(LA.POINTS_REDEEMED_LIFETIME, 0) + COALESCE(LA.POINTS_EXPIRED_LIFETIME, 0)) * 0.01 AS VALUE_GIVEN_GBP,
    CASE
        WHEN LA.POINTS_EARNED_LIFETIME > 0
        THEN (LA.POINTS_EXPIRED_LIFETIME::FLOAT / LA.POINTS_EARNED_LIFETIME) * 100
        ELSE 0
    END AS POINTS_BREAKAGE_RATE_PCT

FROM TECHTREND_DB.DOMAIN.DIM_CUSTOMER AS C
LEFT JOIN LOYALTY_ACTIVITY AS LA
    ON C.CUSTOMER_KEY = LA.CUSTOMER_KEY
LEFT JOIN PURCHASE_LINK AS PL
    ON C.CUSTOMER_KEY = PL.CUSTOMER_KEY

WHERE C.IS_CURRENT = TRUE
  AND C.LOYALTY_MEMBER_FLAG = TRUE;  -- Loyalty members only

-- =============================================================================
-- USAGE EXAMPLES
-- =============================================================================

-- Example 1: Loyalty program summary statistics
-- SELECT
--     loyalty_tier,
--     COUNT(*) AS members,
--     AVG(current_points_balance) AS avg_points_balance,
--     AVG(redemption_rate_pct) AS avg_redemption_rate,
--     SUM(current_points_value_gbp) AS total_points_liability_gbp,
--     AVG(revenue_since_enrolment) AS avg_revenue_per_member
-- FROM TECHTREND_DB.DOMAIN.VW_LOYALTY_SUMMARY
-- GROUP BY loyalty_tier
-- ORDER BY members DESC;

-- Example 2: High-value engaged members for exclusive offers
-- SELECT
--     CUSTOMER_NAME,
--     EMAIL,
--     loyalty_tier,
--     current_points_balance,
--     revenue_since_enrolment,
--     purchases_since_enrolment,
--     loyalty_engagement_status
-- FROM TECHTREND_DB.DOMAIN.VW_LOYALTY_SUMMARY
-- WHERE loyalty_engagement_status = 'Active'
--   AND revenue_since_enrolment >= 1000
--   AND GDPR_CONSENT_FLAG = TRUE
-- ORDER BY revenue_since_enrolment DESC
-- LIMIT 100;

-- Example 3: Lapsed members for re-engagement campaign
-- SELECT
--     CUSTOMER_NAME,
--     EMAIL,
--     loyalty_tier,
--     current_points_balance,
--     last_earn_date,
--     DATEDIFF('day', last_earn_date, CURRENT_DATE()) AS days_since_last_earn
-- FROM TECHTREND_DB.DOMAIN.VW_LOYALTY_SUMMARY
-- WHERE loyalty_engagement_status IN ('Lapsed', 'Dormant')
--   AND current_points_balance >= 100
--   AND GDPR_CONSENT_FLAG = TRUE
-- ORDER BY current_points_balance DESC;

-- Example 4: Points liability and breakage analysis
-- SELECT
--     DATE_TRUNC('month', LOYALTY_ENROLMENT_DATE) AS enrolment_month,
--     COUNT(*) AS members_enrolled,
--     SUM(points_earned_lifetime) AS total_points_earned,
--     SUM(points_redeemed_lifetime) AS total_points_redeemed,
--     SUM(points_expired_lifetime) AS total_points_expired,
--     SUM(current_points_value_gbp) AS points_liability_gbp,
--     AVG(points_breakage_rate_pct) AS avg_breakage_rate_pct
-- FROM TECHTREND_DB.DOMAIN.VW_LOYALTY_SUMMARY
-- GROUP BY DATE_TRUNC('month', LOYALTY_ENROLMENT_DATE)
-- ORDER BY enrolment_month DESC;

-- =============================================================================
-- NOTES
-- =============================================================================
-- 1. Points liability (current_points_value_gbp) represents financial obligation
-- 2. Breakage rate shows % of points that expired (industry average ~10-30%)
-- 3. High redemption rates indicate engaged, value-conscious members
-- 4. Loyalty engagement status helps segment re-engagement campaigns
-- 5. Points value: 100 points = £1.00
-- =============================================================================
