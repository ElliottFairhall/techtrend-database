-- =============================================================================
-- FCT_INVENTORY_SNAPSHOT: Daily Inventory Snapshot Fact Table
-- =============================================================================
-- Purpose:    Track inventory levels over time for trend analysis
-- Grain:      One row per product per store per day
-- Type:       Periodic Snapshot Fact (daily snapshots)
-- Author:     Elliott Fairhall
-- Created:    2026-01-17
-- =============================================================================
-- Data Modeling Concepts Demonstrated:
--   - Periodic Snapshot fact table (point-in-time measures)
--   - Semi-additive measures (can sum across products/stores, not dates)
--   - Stock valuation at cost and retail
--   - Reorder alert flags for operational use
--   - Days of supply calculation
-- =============================================================================

CREATE TABLE IF NOT EXISTS TECHTREND_DB.DOMAIN.FCT_INVENTORY_SNAPSHOT (
    -- Surrogate Key
    INVENTORY_KEY           NUMBER          IDENTITY(1,1) PRIMARY KEY
                            COMMENT 'Surrogate key',

    -- Foreign Keys to Dimensions
    SNAPSHOT_DATE_KEY       NUMBER(8)       NOT NULL
                            COMMENT 'FK to DIM_DATE - snapshot date',
    PRODUCT_KEY             NUMBER          NOT NULL
                            COMMENT 'FK to DIM_PRODUCT',
    STORE_KEY               NUMBER          NOT NULL
                            COMMENT 'FK to DIM_STORE',

    -- Natural Keys (for debugging/reconciliation)
    PRODUCT_ID              NUMBER          NOT NULL
                            COMMENT 'Source product ID',
    STORE_ID                NUMBER          NOT NULL
                            COMMENT 'Source store ID',

    -- Measures - Stock Quantities (semi-additive)
    QUANTITY_ON_HAND        NUMBER          NOT NULL
                            COMMENT 'Total units physically in stock',
    QUANTITY_RESERVED       NUMBER          NOT NULL DEFAULT 0
                            COMMENT 'Units reserved for pending orders',
    QUANTITY_AVAILABLE      NUMBER          NOT NULL
                            COMMENT 'Units available for sale (on_hand - reserved)',
    QUANTITY_ON_ORDER       NUMBER          NOT NULL DEFAULT 0
                            COMMENT 'Units on order from suppliers',
    QUANTITY_IN_TRANSIT     NUMBER          NOT NULL DEFAULT 0
                            COMMENT 'Units being transferred between stores',

    -- Measures - Reorder Thresholds
    REORDER_LEVEL           NUMBER          NOT NULL
                            COMMENT 'Stock level that triggers reorder',
    REORDER_QUANTITY        NUMBER          NOT NULL
                            COMMENT 'Standard quantity to reorder',
    SAFETY_STOCK            NUMBER          NULL
                            COMMENT 'Minimum stock to maintain',
    MAX_STOCK_LEVEL         NUMBER          NULL
                            COMMENT 'Maximum stock capacity',

    -- Measures - Stock Value (semi-additive)
    UNIT_COST               NUMBER(10,2)    NOT NULL
                            COMMENT 'Current cost per unit (GBP)',
    UNIT_PRICE              NUMBER(10,2)    NOT NULL
                            COMMENT 'Current retail price per unit (GBP)',
    STOCK_VALUE_COST        NUMBER(12,2)    NOT NULL
                            COMMENT 'quantity_on_hand * unit_cost (GBP)',
    STOCK_VALUE_RETAIL      NUMBER(12,2)    NOT NULL
                            COMMENT 'quantity_on_hand * unit_price (GBP)',
    POTENTIAL_MARGIN        NUMBER(12,2)    NOT NULL
                            COMMENT 'stock_value_retail - stock_value_cost (GBP)',

    -- Measures - Movement (from previous day)
    UNITS_SOLD_TODAY        NUMBER          NULL
                            COMMENT 'Units sold on snapshot date',
    UNITS_RECEIVED_TODAY    NUMBER          NULL
                            COMMENT 'Units received from suppliers',
    UNITS_TRANSFERRED_IN    NUMBER          NULL
                            COMMENT 'Units transferred in from other stores',
    UNITS_TRANSFERRED_OUT   NUMBER          NULL
                            COMMENT 'Units transferred out to other stores',
    UNITS_WRITTEN_OFF       NUMBER          NULL
                            COMMENT 'Units damaged/stolen/expired',

    -- Derived Metrics
    DAYS_OF_SUPPLY          NUMBER          NULL
                            COMMENT 'Estimated days until stockout based on avg daily sales',
    AVERAGE_DAILY_SALES     NUMBER(8,2)     NULL
                            COMMENT 'Rolling 30-day average daily units sold',
    STOCK_TURN_RATE         NUMBER(6,2)     NULL
                            COMMENT 'Annualised inventory turnover rate',
    WEEKS_OF_COVER          NUMBER(4,1)     NULL
                            COMMENT 'Stock / weekly sales rate',

    -- Alert Flags
    IS_BELOW_REORDER        BOOLEAN         NOT NULL
                            COMMENT 'TRUE if quantity_available < reorder_level',
    IS_BELOW_SAFETY         BOOLEAN         NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if quantity_available < safety_stock',
    IS_OUT_OF_STOCK         BOOLEAN         NOT NULL
                            COMMENT 'TRUE if quantity_available = 0',
    IS_OVERSTOCKED          BOOLEAN         NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if quantity_on_hand > max_stock_level',
    REORDER_REQUIRED        BOOLEAN         NOT NULL
                            COMMENT 'TRUE if reorder should be placed',

    -- Audit
    SOURCE_SYSTEM           VARCHAR(50)     NOT NULL DEFAULT 'TECHTREND_INVENTORY'
                            COMMENT 'Source system identifier',
    SNAPSHOT_TS             TIMESTAMP_NTZ   NOT NULL
                            COMMENT 'When snapshot was taken',
    DW_INSERT_TS            TIMESTAMP_NTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP()
                            COMMENT 'Record creation timestamp',

    -- Constraints
    CONSTRAINT FK_INV_DATE FOREIGN KEY (SNAPSHOT_DATE_KEY)
        REFERENCES TECHTREND_DB.DOMAIN.DIM_DATE(DATE_KEY),
    CONSTRAINT FK_INV_PRODUCT FOREIGN KEY (PRODUCT_KEY)
        REFERENCES TECHTREND_DB.DOMAIN.DIM_PRODUCT(PRODUCT_KEY),
    CONSTRAINT FK_INV_STORE FOREIGN KEY (STORE_KEY)
        REFERENCES TECHTREND_DB.DOMAIN.DIM_STORE(STORE_KEY),
    -- Unique constraint for grain
    CONSTRAINT UQ_INV_SNAPSHOT UNIQUE (SNAPSHOT_DATE_KEY, PRODUCT_KEY, STORE_KEY)
)
COMMENT = 'Daily inventory snapshot fact table. Semi-additive measures for stock levels and valuation.';

-- Clustering for inventory queries
ALTER TABLE TECHTREND_DB.DOMAIN.FCT_INVENTORY_SNAPSHOT CLUSTER BY (SNAPSHOT_DATE_KEY, PRODUCT_KEY);

-- Search optimization for stock alerts
ALTER TABLE TECHTREND_DB.DOMAIN.FCT_INVENTORY_SNAPSHOT ADD SEARCH OPTIMIZATION ON EQUALITY(IS_OUT_OF_STOCK, IS_BELOW_REORDER);
