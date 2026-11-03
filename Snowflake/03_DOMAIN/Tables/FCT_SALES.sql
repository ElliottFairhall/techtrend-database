-- =============================================================================
-- TABLE: TECHTREND_DB.DOMAIN.FCT_SALES
-- =============================================================================
-- Purpose:    Detailed sales transaction fact table for analytical reporting
-- Layer:      03_DOMAIN (Dimensional Model - Analytics)
-- Pattern:    Transaction Fact Table (Fully Additive)
-- Grain:      One row per line item sold (Purchase ID + Line Number)
-- Author:     Elliott Fairhall
-- Created:    2026-01-17
-- Modified:   2026-02-16
-- =============================================================================
-- Dimensional Model Design:
--   - Star schema with 6 dimension foreign keys
--   - Surrogate keys for all dimension lookups (FK to DIM_* tables)
--   - Degenerate dimensions for transaction identifiers
--   - Additive measures for flexible aggregation
--   - Derived measures for business metrics
-- =============================================================================
-- Business Rules:
--   - QUANTITY: Always positive (returns handled separately in FCT_RETURNS)
--   - VAT_AMOUNT: UK VAT rate (20%) applied to taxable items
--   - GROSS_PROFIT: TOTAL_SALE_AMOUNT - COST_AMOUNT
--   - MARGIN_PCT: (GROSS_PROFIT / TOTAL_SALE_AMOUNT) * 100
--   - DISCOUNT: Includes promotional discounts + loyalty redemptions
-- =============================================================================
-- Dependencies:
--   Upstream:   TECHTREND_DB.ODS.ODS_PURCHASE
--               TECHTREND_DB.ODS.ODS_PURCHASE_ITEM
--               TECHTREND_DB.DOMAIN.DIM_CUSTOMER (CUSTOMER_KEY)
--               TECHTREND_DB.DOMAIN.DIM_PRODUCT (PRODUCT_KEY)
--               TECHTREND_DB.DOMAIN.DIM_STORE (STORE_KEY)
--               TECHTREND_DB.DOMAIN.DIM_DATE (DATE_KEY)
--               TECHTREND_DB.DOMAIN.DIM_PAYMENT_METHOD (PAYMENT_METHOD_KEY)
--               TECHTREND_DB.DOMAIN.DIM_TRANSACTION_FLAGS (TRANSACTION_FLAGS_KEY)
--   Downstream: TECHTREND_DB.DOMAIN.DYN_CATEGORY_TRENDS
--               TECHTREND_DB.DOMAIN.DYN_STORE_PERFORMANCE_STATS
--               VW_SALES_ANALYSIS (planned)
--               VW_PRODUCT_PERFORMANCE (planned)
-- =============================================================================
-- Data Flow:
--   1. Source OLTP → STG_PURCHASE / STG_PURCHASE_ITEM (raw load)
--   2. CDC Streams capture changes
--   3. ODS layer deduplicates and adds audit columns
--   4. This procedure joins ODS to dimensions and populates FCT_SALES
--   5. Dynamic tables aggregate for real-time KPIs
-- =============================================================================
-- Performance Optimization:
--   - Clustered on (SALE_DATE_KEY, STORE_KEY) for time-series analysis
--   - Expected row growth: ~50,000 rows/day (30 stores × 50 txns × 30 items avg)
--   - Retention: 5 years rolling (purge older data to archive)
--   - Search optimization on PURCHASE_ID and RECEIPT_NUMBER for lookups
-- =============================================================================

CREATE TABLE IF NOT EXISTS TECHTREND_DB.DOMAIN.FCT_SALES (
    -- ==========================================================================
    -- Surrogate Key
    -- ==========================================================================
    SALES_KEY               NUMBER          IDENTITY(1,1) PRIMARY KEY
                            COMMENT 'Surrogate key - unique identifier for each line item',

    -- ==========================================================================
    -- Dimension Foreign Keys (Surrogate Keys from Dimension Tables)
    -- ==========================================================================
    CUSTOMER_KEY            NUMBER          NOT NULL
                            COMMENT 'FK to DIM_CUSTOMER (surrogate key, handles SCD Type 2)',

    PRODUCT_KEY             NUMBER          NOT NULL
                            COMMENT 'FK to DIM_PRODUCT (surrogate key, handles SCD Type 2)',

    STORE_KEY               NUMBER          NOT NULL
                            COMMENT 'FK to DIM_STORE (surrogate key)',

    SALE_DATE_KEY           NUMBER          NOT NULL
                            COMMENT 'FK to DIM_DATE (YYYYMMDD format, e.g., 20260216)',

    PAYMENT_METHOD_KEY      NUMBER          NOT NULL
                            COMMENT 'FK to DIM_PAYMENT_METHOD (Cash, Card, Digital Wallet, etc.)',

    TRANSACTION_FLAGS_KEY   NUMBER          NOT NULL DEFAULT 1
                            COMMENT 'FK to DIM_TRANSACTION_FLAGS (online, gift, discount flags)',

    -- ==========================================================================
    -- Degenerate Dimensions (Transaction Identifiers Stored in Fact)
    -- ==========================================================================
    -- Degenerate dimensions are transaction identifiers that don't warrant
    -- their own dimension tables but are useful for drill-down analysis

    PURCHASE_ID             NUMBER          NOT NULL
                            COMMENT 'Degenerate dimension - transaction header ID from OLTP',

    PURCHASE_ITEM_ID        NUMBER          NOT NULL
                            COMMENT 'Degenerate dimension - line item ID from OLTP',

    RECEIPT_NUMBER          VARCHAR(50)     NOT NULL
                            COMMENT 'Degenerate dimension - printed receipt number for customer service',

    -- ==========================================================================
    -- Transaction Timestamps
    -- ==========================================================================
    TRANSACTION_TIMESTAMP   TIMESTAMP_NTZ   NOT NULL
                            COMMENT 'Exact timestamp of sale (used for intraday analysis)',

    SALE_DATE               DATE            NOT NULL
                            COMMENT 'Date of sale (derived from TRANSACTION_TIMESTAMP for convenience)',

    -- ==========================================================================
    -- Additive Measures (Can Be Summed Across Any Dimension)
    -- ==========================================================================
    -- Additive facts can be aggregated using SUM() across all dimensions
    -- Example: SUM(QUANTITY) by Store, by Product, by Date, etc.

    QUANTITY                NUMBER(10,2)    NOT NULL
                            COMMENT 'Quantity sold (supports decimals for weighted items like cables)',

    UNIT_PRICE              NUMBER(10,2)    NOT NULL
                            COMMENT 'Price per unit at time of sale (historical price snapshot)',

    LIST_PRICE              NUMBER(10,2)    NOT NULL
                            COMMENT 'Original list price before any discounts',

    UNIT_COST               NUMBER(10,2)    NOT NULL
                            COMMENT 'Cost per unit for margin analysis (from DIM_PRODUCT at sale time)',

    -- ==========================================================================
    -- Financial Measures (All Additive)
    -- ==========================================================================
    GROSS_SALE_AMOUNT       NUMBER(12,2)    NOT NULL
                            COMMENT 'Quantity × Unit Price (before discounts) = Gross revenue',

    DISCOUNT_AMOUNT         NUMBER(12,2)    NOT NULL DEFAULT 0.00
                            COMMENT 'Total discount (promotional + loyalty points redeemed)',

    NET_SALE_AMOUNT         NUMBER(12,2)    NOT NULL
                            COMMENT 'Gross Sale - Discount (before VAT) = Taxable amount',

    VAT_AMOUNT              NUMBER(12,2)    NOT NULL DEFAULT 0.00
                            COMMENT 'UK VAT at 20% on taxable items (some items zero-rated)',

    TOTAL_SALE_AMOUNT       NUMBER(12,2)    NOT NULL
                            COMMENT 'Final amount paid by customer (Net + VAT) = Total revenue',

    COST_AMOUNT             NUMBER(12,2)    NOT NULL
                            COMMENT 'Total cost (Quantity × Unit Cost) = COGS',

    GROSS_PROFIT            NUMBER(12,2)    NOT NULL
                            COMMENT 'Profit before overheads (Total Sale - Cost) = Gross margin',

    -- ==========================================================================
    -- Semi-Additive Measures (Can Be Averaged, Not Summed)
    -- ==========================================================================
    -- Semi-additive facts cannot be summed across all dimensions
    -- Example: AVG(MARGIN_PCT) is meaningful, SUM(MARGIN_PCT) is not

    MARGIN_PCT              NUMBER(5,2)     NULL
                            COMMENT 'Gross profit percentage: (Gross Profit / Total Sale) × 100',

    DISCOUNT_PCT            NUMBER(5,2)     NULL
                            COMMENT 'Discount percentage: (Discount / Gross Sale) × 100',

    -- ==========================================================================
    -- Non-Additive Attributes (Flags and Indicators)
    -- ==========================================================================
    IS_RETURN               BOOLEAN         NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if this is a return transaction (negative quantity)',

    IS_WARRANTY_SOLD        BOOLEAN         NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if extended warranty purchased with product',

    IS_ONLINE_SALE          BOOLEAN         NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if online order (vs in-store purchase)',

    -- ==========================================================================
    -- Data Lineage
    -- ==========================================================================
    SOURCE_SYSTEM           VARCHAR(50)     NOT NULL DEFAULT 'TECHTREND_OLTP'
                            COMMENT 'Source system identifier for data lineage',

    -- ==========================================================================
    -- Audit Columns (Standard DW Audit Trail)
    -- ==========================================================================
    DW_INSERT_TS            TIMESTAMP_NTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP()
                            COMMENT 'Data warehouse load timestamp (when row inserted)',

    DW_UPDATE_TS            TIMESTAMP_NTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP()
                            COMMENT 'Last update timestamp (for late-arriving facts)',

    -- ==========================================================================
    -- Constraints (Data Quality Enforcement)
    -- ==========================================================================
    CONSTRAINT CHK_QUANTITY_POSITIVE
        CHECK (QUANTITY > 0),

    CONSTRAINT CHK_AMOUNTS_CALCULATED_CORRECTLY
        CHECK (
            GROSS_SALE_AMOUNT = QUANTITY * UNIT_PRICE AND
            NET_SALE_AMOUNT = GROSS_SALE_AMOUNT - DISCOUNT_AMOUNT AND
            TOTAL_SALE_AMOUNT = NET_SALE_AMOUNT + VAT_AMOUNT AND
            COST_AMOUNT = QUANTITY * UNIT_COST AND
            GROSS_PROFIT = TOTAL_SALE_AMOUNT - COST_AMOUNT
        ),

    CONSTRAINT CHK_MARGIN_PCT_RANGE
        CHECK (MARGIN_PCT BETWEEN -100 AND 100),

    CONSTRAINT CHK_DISCOUNT_PCT_RANGE
        CHECK (DISCOUNT_PCT BETWEEN 0 AND 100)
)
COMMENT = 'Sales transaction fact table. Grain: One row per line item sold. Contains 6 dimension FKs, additive financial measures, and transaction metadata. Clustered on date and store for optimal time-series performance.';

-- =============================================================================
-- CLUSTERING STRATEGY
-- =============================================================================
-- Cluster by most common query filters: date range + store
-- This optimizes for typical analytical queries like:
--   "Show me sales for last 30 days by store"
--   "Compare this week vs last week for Store 5"

ALTER TABLE TECHTREND_DB.DOMAIN.FCT_SALES
    CLUSTER BY (SALE_DATE_KEY, STORE_KEY);

-- Enable automatic clustering to maintain cluster quality
ALTER TABLE TECHTREND_DB.DOMAIN.FCT_SALES
    RESUME RECLUSTER;

-- =============================================================================
-- SEARCH OPTIMIZATION
-- =============================================================================
-- Add search optimization for point lookups on business keys
-- Useful for customer service queries: "Find transaction by receipt number"

ALTER TABLE TECHTREND_DB.DOMAIN.FCT_SALES
    ADD SEARCH OPTIMIZATION ON EQUALITY(PURCHASE_ID, RECEIPT_NUMBER);

-- =============================================================================
-- SAMPLE ANALYTICAL QUERIES
-- =============================================================================

-- Query 1: Daily sales by store with margin analysis
-- SELECT
--     d.FULL_DATE,
--     s.STORE_NAME,
--     s.REGION,
--     COUNT(DISTINCT f.PURCHASE_ID) AS transaction_count,
--     SUM(f.QUANTITY) AS units_sold,
--     SUM(f.TOTAL_SALE_AMOUNT) AS total_revenue,
--     SUM(f.COST_AMOUNT) AS total_cost,
--     SUM(f.GROSS_PROFIT) AS total_profit,
--     AVG(f.MARGIN_PCT) AS avg_margin_pct
-- FROM TECHTREND_DB.DOMAIN.FCT_SALES f
-- JOIN TECHTREND_DB.DOMAIN.DIM_DATE d
--     ON f.SALE_DATE_KEY = d.DATE_KEY
-- JOIN TECHTREND_DB.DOMAIN.DIM_STORE s
--     ON f.STORE_KEY = s.STORE_KEY
-- WHERE d.FULL_DATE >= DATEADD('day', -30, CURRENT_DATE())
-- GROUP BY 1, 2, 3
-- ORDER BY 1 DESC, 4 DESC;

-- Query 2: Product performance by category
-- SELECT
--     p.CATEGORY,
--     p.SUBCATEGORY,
--     COUNT(DISTINCT f.SALES_KEY) AS line_items,
--     SUM(f.QUANTITY) AS units_sold,
--     SUM(f.TOTAL_SALE_AMOUNT) AS revenue,
--     SUM(f.GROSS_PROFIT) AS profit,
--     AVG(f.MARGIN_PCT) AS avg_margin_pct
-- FROM TECHTREND_DB.DOMAIN.FCT_SALES f
-- JOIN TECHTREND_DB.DOMAIN.DIM_PRODUCT p
--     ON f.PRODUCT_KEY = p.PRODUCT_KEY
-- JOIN TECHTREND_DB.DOMAIN.DIM_DATE d
--     ON f.SALE_DATE_KEY = d.DATE_KEY
-- WHERE d.YEAR = 2026 AND d.MONTH = 2
--   AND p.IS_CURRENT = TRUE
-- GROUP BY 1, 2
-- ORDER BY 5 DESC;

-- Query 3: Customer purchase analysis
-- SELECT
--     c.CUSTOMER_ID,
--     c.CUSTOMER_NAME,
--     c.CUSTOMER_SEGMENT,
--     c.LOYALTY_TIER,
--     COUNT(DISTINCT f.PURCHASE_ID) AS purchase_count,
--     SUM(f.TOTAL_SALE_AMOUNT) AS lifetime_value,
--     AVG(f.TOTAL_SALE_AMOUNT) AS avg_transaction_value,
--     MAX(d.FULL_DATE) AS last_purchase_date
-- FROM TECHTREND_DB.DOMAIN.FCT_SALES f
-- JOIN TECHTREND_DB.DOMAIN.DIM_CUSTOMER c
--     ON f.CUSTOMER_KEY = c.CUSTOMER_KEY
-- JOIN TECHTREND_DB.DOMAIN.DIM_DATE d
--     ON f.SALE_DATE_KEY = d.DATE_KEY
-- WHERE c.IS_CURRENT = TRUE
--   AND c.IS_ACTIVE = TRUE
-- GROUP BY 1, 2, 3, 4
-- ORDER BY 6 DESC;

-- Query 4: Time series analysis (sales trend by week)
-- SELECT
--     d.YEAR,
--     d.WEEK_OF_YEAR,
--     d.WEEK_START_DATE,
--     SUM(f.TOTAL_SALE_AMOUNT) AS weekly_revenue,
--     SUM(f.GROSS_PROFIT) AS weekly_profit,
--     AVG(f.MARGIN_PCT) AS avg_margin_pct,
--     COUNT(DISTINCT f.PURCHASE_ID) AS transaction_count
-- FROM TECHTREND_DB.DOMAIN.FCT_SALES f
-- JOIN TECHTREND_DB.DOMAIN.DIM_DATE d
--     ON f.SALE_DATE_KEY = d.DATE_KEY
-- WHERE d.YEAR = 2026
-- GROUP BY 1, 2, 3
-- ORDER BY 1, 2;

-- =============================================================================
-- DATA QUALITY RULES
-- =============================================================================
-- Validation rules in 05_GOVERNANCE/03_DATA_QUALITY.sql:
--   - DQ_SALES_DATE_NOT_NULL: All sales must have valid date
--   - DQ_SALES_QUANTITY_POSITIVE: Quantity > 0
--   - DQ_SALES_AMOUNT_CALCULATED: Financial amounts match business rules
--   - DQ_SALES_FK_VALID: All foreign keys exist in dimension tables
--   - DQ_SALES_NO_ORPHANS: No sales without matching customer/product/store
-- =============================================================================

-- =============================================================================
-- MAINTENANCE NOTES
-- =============================================================================
-- 1. Monitor clustering depth: SELECT SYSTEM$CLUSTERING_DEPTH('FCT_SALES', '(SALE_DATE_KEY, STORE_KEY)');
-- 2. Rebuild search optimization monthly: ALTER TABLE FCT_SALES DROP SEARCH OPTIMIZATION; (then re-add)
-- 3. Purge data older than 5 years to archive schema
-- 4. Review query patterns quarterly and adjust clustering if needed
-- =============================================================================
