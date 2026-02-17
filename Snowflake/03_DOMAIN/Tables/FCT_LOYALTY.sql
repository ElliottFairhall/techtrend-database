-- =============================================================================
-- FCT_LOYALTY: Loyalty Programme Transaction Fact Table
-- =============================================================================
-- Purpose:    Track loyalty points earn/redeem/adjust events
-- Grain:      One row per loyalty transaction (points event)
-- Author:     Elliott Fairhall
-- Created:    2026-01-17
-- =============================================================================
-- Data Modeling Concepts Demonstrated:
--   - Transaction fact table (event-based)
--   - Degenerate dimension (source transaction ID)
--   - Factless fact pattern (some rows have zero points for enrolment)
--   - Running balance as snapshot measure
--   - Relationship to FCT_SALES for earn events
-- =============================================================================

CREATE TABLE IF NOT EXISTS TECHTREND_DB.DOMAIN.FCT_LOYALTY (
    -- Surrogate Key
    LOYALTY_KEY             NUMBER          IDENTITY(1,1) PRIMARY KEY
                            COMMENT 'Surrogate key',

    -- Degenerate Dimension
    LOYALTY_TRANSACTION_ID  NUMBER          NOT NULL
                            COMMENT 'Source system transaction ID',

    -- Foreign Keys to Dimensions
    TRANSACTION_DATE_KEY    NUMBER(8)       NOT NULL
                            COMMENT 'FK to DIM_DATE - when points were processed',
    CUSTOMER_KEY            NUMBER          NOT NULL
                            COMMENT 'FK to DIM_CUSTOMER',
    STORE_KEY               NUMBER          NOT NULL
                            COMMENT 'FK to DIM_STORE - where transaction occurred',
    STAFF_KEY               NUMBER          NULL
                            COMMENT 'FK to DIM_STAFF - who processed (NULL for online)',

    -- Relationship to Sales Fact
    RELATED_PURCHASE_ID     NUMBER          NULL
                            COMMENT 'Purchase ID if points earned from sale',
    RELATED_SALES_KEY       NUMBER          NULL
                            COMMENT 'FK to FCT_SALES - for earn events',

    -- Transaction Classification
    TRANSACTION_TYPE        VARCHAR(20)     NOT NULL
                            COMMENT 'EARN, REDEEM, ADJUST, EXPIRE, TRANSFER, BONUS',
    TRANSACTION_SUBTYPE     VARCHAR(30)     NULL
                            COMMENT 'Detailed type: Purchase Earn, Birthday Bonus, Referral, etc.',

    -- Measures - Points
    POINTS_AMOUNT           NUMBER          NOT NULL
                            COMMENT 'Points: positive for earn/bonus, negative for redeem/expire',
    POINTS_ABS              NUMBER          NOT NULL
                            COMMENT 'Absolute value of points (always positive)',

    -- Measures - Value
    POINTS_VALUE_GBP        NUMBER(10,2)    NULL
                            COMMENT 'Monetary value of points (1 point = 0.01 GBP)',
    PURCHASE_AMOUNT_GBP     NUMBER(12,2)    NULL
                            COMMENT 'Associated purchase amount (for earn events)',

    -- Measures - Balance (semi-additive - snapshot)
    RUNNING_BALANCE         NUMBER          NULL
                            COMMENT 'Customer points balance after this transaction',
    BALANCE_VALUE_GBP       NUMBER(10,2)    NULL
                            COMMENT 'Monetary value of balance',

    -- Context
    EARN_REASON             VARCHAR(50)     NULL
                            COMMENT 'For EARN: Purchase, Bonus, Referral, Birthday, Welcome',
    REDEEM_REASON           VARCHAR(50)     NULL
                            COMMENT 'For REDEEM: Discount, Gift Card, Partner Reward',
    ADJUST_REASON           VARCHAR(100)    NULL
                            COMMENT 'For ADJUST: Customer Service, Correction, Promotion',
    NOTES                   VARCHAR(500)    NULL
                            COMMENT 'Additional transaction notes',

    -- Status
    IS_VOIDED               BOOLEAN         NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if transaction was reversed',
    VOIDED_REASON           VARCHAR(100)    NULL
                            COMMENT 'Reason for void',
    VOIDED_TS               TIMESTAMP_NTZ   NULL
                            COMMENT 'When transaction was voided',

    -- Audit
    SOURCE_SYSTEM           VARCHAR(50)     NOT NULL DEFAULT 'TECHTREND_LOYALTY'
                            COMMENT 'Source system identifier',
    DW_INSERT_TS            TIMESTAMP_NTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP()
                            COMMENT 'Record creation timestamp',

    -- Constraints
    CONSTRAINT FK_LOYALTY_DATE FOREIGN KEY (TRANSACTION_DATE_KEY)
        REFERENCES TECHTREND_DB.DOMAIN.DIM_DATE(DATE_KEY),
    CONSTRAINT FK_LOYALTY_CUSTOMER FOREIGN KEY (CUSTOMER_KEY)
        REFERENCES TECHTREND_DB.DOMAIN.DIM_CUSTOMER(CUSTOMER_KEY),
    CONSTRAINT FK_LOYALTY_STORE FOREIGN KEY (STORE_KEY)
        REFERENCES TECHTREND_DB.DOMAIN.DIM_STORE(STORE_KEY)
)
COMMENT = 'Loyalty programme transaction fact table. Tracks points earn, redeem, adjust, and expire events.';

-- Clustering for common query patterns
ALTER TABLE TECHTREND_DB.DOMAIN.FCT_LOYALTY CLUSTER BY (TRANSACTION_DATE_KEY, CUSTOMER_KEY);

-- Search optimization
ALTER TABLE TECHTREND_DB.DOMAIN.FCT_LOYALTY ADD SEARCH OPTIMIZATION ON EQUALITY(LOYALTY_KEY, CUSTOMER_KEY);
