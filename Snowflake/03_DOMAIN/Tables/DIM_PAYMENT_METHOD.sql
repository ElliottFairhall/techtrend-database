-- =============================================================================
-- DIM_PAYMENT_METHOD: Payment Method Reference Dimension
-- =============================================================================
-- Purpose:    Reference data for payment methods used in transactions
-- Pattern:    SCD Type 0 (static reference data)
-- Grain:      One row per payment method
-- Author:     Elliott Fairhall
-- Created:    2026-01-17
-- =============================================================================
-- Data Modeling Concepts Demonstrated:
--   - Reference/lookup dimension
--   - Static dimension (rarely changes)
--   - Processing fee data for financial calculations
--   - UK payment method categorisation
-- =============================================================================

CREATE TABLE IF NOT EXISTS TECHTREND_DB.DOMAIN.DIM_PAYMENT_METHOD (
    -- Surrogate Key
    PAYMENT_METHOD_KEY NUMBER IDENTITY (1, 1) PRIMARY KEY
                            COMMENT 'Surrogate key',

    -- Business Key
    PAYMENT_METHOD_CODE VARCHAR(20) NOT NULL UNIQUE
                            COMMENT 'Code: CASH, CARD_DEBIT, CARD_CREDIT, APPLE_PAY, etc.',

    -- Display Attributes
    PAYMENT_METHOD_NAME VARCHAR(50) NOT NULL
                            COMMENT 'Display name: Cash, Debit Card, Credit Card, Apple Pay',
    PAYMENT_METHOD_DESC VARCHAR(255) NULL
                            COMMENT 'Description of payment method',

    -- Categorisation
    PAYMENT_CATEGORY VARCHAR(30) NOT NULL
                            COMMENT 'Category: Cash, Card, Digital Wallet, Finance, Voucher',
    PAYMENT_SUBCATEGORY VARCHAR(30) NULL
                            COMMENT 'Subcategory: Debit, Credit, Prepaid, BNPL',

    -- Card Network (if applicable)
    CARD_NETWORK VARCHAR(20) NULL
                            COMMENT 'Visa, Mastercard, Amex, Discover (NULL for non-card)',
    CARD_TYPE VARCHAR(20) NULL
                            COMMENT 'Consumer, Business, Corporate (NULL for non-card)',

    -- Features
    IS_CONTACTLESS BOOLEAN NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if contactless payment supported',
    IS_ONLINE_ENABLED BOOLEAN NOT NULL DEFAULT TRUE
                            COMMENT 'TRUE if can be used for online orders',
    IS_REFUNDABLE BOOLEAN NOT NULL DEFAULT TRUE
                            COMMENT 'TRUE if refunds supported to this method',
    REQUIRES_SIGNATURE BOOLEAN NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if signature required (legacy)',

    -- Financial Attributes
    PROCESSING_FEE_PERCENT NUMBER(4, 2) NULL
                            COMMENT 'Transaction processing fee as percentage',
    PROCESSING_FEE_FIXED NUMBER(6, 2) NULL
                            COMMENT 'Fixed transaction fee (GBP)',
    SETTLEMENT_DAYS NUMBER NULL
                            COMMENT 'Days until funds settle',
    CHARGEBACK_RISK VARCHAR(10) NULL
                            COMMENT 'Low, Medium, High chargeback risk',

    -- Status
    IS_ACTIVE BOOLEAN NOT NULL DEFAULT TRUE
                            COMMENT 'FALSE if payment method no longer accepted',
    ACTIVE_FROM_DATE DATE NULL
                            COMMENT 'Date payment method became available',
    ACTIVE_TO_DATE DATE NULL
                            COMMENT 'Date payment method was retired',

    -- Display Order
    SORT_ORDER NUMBER NULL
                            COMMENT 'Display order in reports/UI',

    -- Audit
    DW_INSERT_TS TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP()
                            COMMENT 'Record creation timestamp'
)
COMMENT = 'Payment method reference dimension with processing fees and settlement information.';

-- Pre-populate with common UK payment methods
INSERT INTO TECHTREND_DB.DOMAIN.DIM_PAYMENT_METHOD
    (PAYMENT_METHOD_CODE, PAYMENT_METHOD_NAME, PAYMENT_CATEGORY, PAYMENT_SUBCATEGORY,
     CARD_NETWORK, IS_CONTACTLESS, PROCESSING_FEE_PERCENT, SETTLEMENT_DAYS, SORT_ORDER)
SELECT * FROM VALUES
    ('CASH', 'Cash', 'Cash', NULL, NULL, FALSE, 0.00, 0, 1),
    ('CARD_DEBIT', 'Debit Card', 'Card', 'Debit', NULL, TRUE, 0.35, 2, 2),
    ('CARD_CREDIT', 'Credit Card', 'Card', 'Credit', NULL, TRUE, 1.50, 3, 3),
    ('CARD_VISA', 'Visa', 'Card', 'Debit', 'Visa', TRUE, 0.35, 2, 4),
    ('CARD_MC', 'Mastercard', 'Card', 'Debit', 'Mastercard', TRUE, 0.35, 2, 5),
    ('CARD_AMEX', 'American Express', 'Card', 'Credit', 'Amex', TRUE, 2.50, 3, 6),
    ('APPLE_PAY', 'Apple Pay', 'Digital Wallet', 'Mobile', NULL, TRUE, 0.35, 2, 7),
    ('GOOGLE_PAY', 'Google Pay', 'Digital Wallet', 'Mobile', NULL, TRUE, 0.35, 2, 8),
    ('SAMSUNG_PAY', 'Samsung Pay', 'Digital Wallet', 'Mobile', NULL, TRUE, 0.35, 2, 9),
    ('PAYPAL', 'PayPal', 'Digital Wallet', 'Online', NULL, FALSE, 2.90, 1, 10),
    ('KLARNA', 'Klarna', 'Finance', 'BNPL', NULL, FALSE, 3.00, 14, 11),
    ('CLEARPAY', 'Clearpay', 'Finance', 'BNPL', NULL, FALSE, 3.00, 14, 12),
    ('GIFT_CARD', 'Gift Card', 'Voucher', 'Gift', NULL, FALSE, 0.00, 0, 13),
    ('STORE_CREDIT', 'Store Credit', 'Voucher', 'Credit', NULL, FALSE, 0.00, 0, 14),
    ('LOYALTY_PTS', 'Loyalty Points', 'Voucher', 'Points', NULL, FALSE, 0.00, 0, 15)
WHERE NOT EXISTS (SELECT 1 FROM TECHTREND_DB.DOMAIN.DIM_PAYMENT_METHOD);
