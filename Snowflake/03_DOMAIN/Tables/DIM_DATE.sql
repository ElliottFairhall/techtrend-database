-- =============================================================================
-- DIM_DATE: Calendar/Date Dimension (Role-Playing Dimension)
-- =============================================================================
-- Purpose:    Comprehensive date dimension for time-based analysis
-- Pattern:    SCD Type 0 (fixed/static dimension)
-- Grain:      One row per calendar day
-- Date Range: 2020-01-01 to 2030-12-31 (11 years)
-- Author:     Elliott Fairhall
-- Created:    2026-01-17
-- =============================================================================
-- Data Modeling Concepts Demonstrated:
--   - Role-playing dimension (can be joined multiple times with different aliases)
--   - Pre-computed date attributes for query performance
--   - UK fiscal year support (April to March)
--   - UK bank holidays integration
--   - Integer surrogate key in YYYYMMDD format for partition pruning
-- =============================================================================

CREATE TABLE IF NOT EXISTS TECHTREND_DB.DOMAIN.DIM_DATE (
    -- Surrogate Key (YYYYMMDD format for partition pruning)
    DATE_KEY                NUMBER(8)       NOT NULL PRIMARY KEY
                            COMMENT 'Surrogate key in YYYYMMDD format (e.g., 20260117)',

    -- Natural Key
    FULL_DATE               DATE            NOT NULL UNIQUE
                            COMMENT 'Calendar date',

    -- Day Attributes
    DAY_OF_WEEK             NUMBER(1)       NOT NULL
                            COMMENT '1=Monday, 7=Sunday (ISO standard)',
    DAY_NAME                VARCHAR(10)     NOT NULL
                            COMMENT 'Full day name: Monday, Tuesday, etc.',
    DAY_NAME_SHORT          VARCHAR(3)      NOT NULL
                            COMMENT 'Abbreviated: Mon, Tue, Wed, etc.',
    DAY_OF_MONTH            NUMBER(2)       NOT NULL
                            COMMENT 'Day of month: 1-31',
    DAY_OF_YEAR             NUMBER(3)       NOT NULL
                            COMMENT 'Day of year: 1-366',

    -- Week Attributes
    WEEK_OF_YEAR            NUMBER(2)       NOT NULL
                            COMMENT 'ISO week number: 1-53',
    WEEK_OF_MONTH           NUMBER(1)       NOT NULL
                            COMMENT 'Week of month: 1-5',
    WEEK_START_DATE         DATE            NOT NULL
                            COMMENT 'Monday of the week',
    WEEK_END_DATE           DATE            NOT NULL
                            COMMENT 'Sunday of the week',

    -- Month Attributes
    MONTH_NUMBER            NUMBER(2)       NOT NULL
                            COMMENT 'Month number: 1-12',
    MONTH_NAME              VARCHAR(10)     NOT NULL
                            COMMENT 'Full month name: January, February, etc.',
    MONTH_NAME_SHORT        VARCHAR(3)      NOT NULL
                            COMMENT 'Abbreviated: Jan, Feb, Mar, etc.',
    MONTH_START_DATE        DATE            NOT NULL
                            COMMENT 'First day of month',
    MONTH_END_DATE          DATE            NOT NULL
                            COMMENT 'Last day of month',
    DAYS_IN_MONTH           NUMBER(2)       NOT NULL
                            COMMENT 'Total days in month: 28-31',

    -- Quarter Attributes (Calendar)
    QUARTER_NUMBER          NUMBER(1)       NOT NULL
                            COMMENT 'Calendar quarter: 1-4',
    QUARTER_NAME            VARCHAR(2)      NOT NULL
                            COMMENT 'Q1, Q2, Q3, Q4',
    QUARTER_START_DATE      DATE            NOT NULL
                            COMMENT 'First day of quarter',
    QUARTER_END_DATE        DATE            NOT NULL
                            COMMENT 'Last day of quarter',

    -- Year Attributes (Calendar)
    YEAR_NUMBER             NUMBER(4)       NOT NULL
                            COMMENT 'Calendar year: e.g., 2026',
    YEAR_START_DATE         DATE            NOT NULL
                            COMMENT 'January 1st of year',
    YEAR_END_DATE           DATE            NOT NULL
                            COMMENT 'December 31st of year',
    IS_LEAP_YEAR            BOOLEAN         NOT NULL
                            COMMENT 'TRUE if leap year',

    -- UK Fiscal Year (April to March)
    FISCAL_YEAR             NUMBER(4)       NOT NULL
                            COMMENT 'UK fiscal year (Apr-Mar): e.g., 2025 for Apr 2025 - Mar 2026',
    FISCAL_QUARTER          NUMBER(1)       NOT NULL
                            COMMENT 'UK fiscal quarter: 1-4',
    FISCAL_MONTH            NUMBER(2)       NOT NULL
                            COMMENT 'Month in fiscal year: 1-12 (Apr=1, Mar=12)',

    -- Relative Date Flags
    IS_CURRENT_DAY          BOOLEAN         NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if today (requires daily update)',
    IS_CURRENT_WEEK         BOOLEAN         NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if current week',
    IS_CURRENT_MONTH        BOOLEAN         NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if current month',
    IS_CURRENT_QUARTER      BOOLEAN         NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if current quarter',
    IS_CURRENT_YEAR         BOOLEAN         NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if current year',

    -- Period Boundary Flags
    IS_WEEKEND              BOOLEAN         NOT NULL
                            COMMENT 'TRUE if Saturday or Sunday',
    IS_WEEKDAY              BOOLEAN         NOT NULL
                            COMMENT 'TRUE if Monday-Friday',
    IS_MONTH_START          BOOLEAN         NOT NULL
                            COMMENT 'TRUE if first day of month',
    IS_MONTH_END            BOOLEAN         NOT NULL
                            COMMENT 'TRUE if last day of month',
    IS_QUARTER_START        BOOLEAN         NOT NULL
                            COMMENT 'TRUE if first day of quarter',
    IS_QUARTER_END          BOOLEAN         NOT NULL
                            COMMENT 'TRUE if last day of quarter',
    IS_YEAR_START           BOOLEAN         NOT NULL
                            COMMENT 'TRUE if January 1st',
    IS_YEAR_END             BOOLEAN         NOT NULL
                            COMMENT 'TRUE if December 31st',

    -- UK Bank Holidays
    IS_UK_BANK_HOLIDAY      BOOLEAN         NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if UK bank holiday',
    UK_BANK_HOLIDAY_NAME    VARCHAR(50)     NULL
                            COMMENT 'Name of bank holiday: New Year, Easter Monday, etc.',

    -- Retail Calendar (useful for like-for-like comparisons)
    RETAIL_WEEK_NUMBER      NUMBER(2)       NULL
                            COMMENT 'Retail calendar week (4-5-4 pattern)',
    RETAIL_PERIOD           NUMBER(2)       NULL
                            COMMENT 'Retail period: 1-13',
    PRIOR_YEAR_DATE         DATE            NULL
                            COMMENT 'Same day last year (for YoY comparisons)',

    -- Audit
    DW_INSERT_TS            TIMESTAMP_NTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP()
                            COMMENT 'Record creation timestamp'
)
COMMENT = 'Date dimension with UK fiscal year, bank holidays, and retail calendar support. Role-playing dimension for sales, orders, and timesheet dates.';

-- Create indexes for common query patterns
ALTER TABLE TECHTREND_DB.DOMAIN.DIM_DATE ADD SEARCH OPTIMIZATION ON EQUALITY(DATE_KEY);
ALTER TABLE TECHTREND_DB.DOMAIN.DIM_DATE ADD SEARCH OPTIMIZATION ON EQUALITY(FULL_DATE);
