-- =============================================================================
-- PROCEDURE: TECHTREND_DB.DOMAIN.PRC_LOAD_DIM_DATE
-- =============================================================================
-- Purpose:    Populate DIM_DATE dimension with 5 years of calendar data
-- Layer:      03_DOMAIN (Dimensional Model)
-- Pattern:    SCD Type 0 (Fixed Dimension - No Changes After Load)
-- Author:     Elliott Fairhall
-- Created:    2026-02-16
-- Modified:   2026-02-16
-- =============================================================================
-- Date Dimension Design:
--   - One row per day for 5 years (2024-01-01 to 2028-12-31)
--   - DATE_KEY in YYYYMMDD format (integer) for efficient joins
--   - UK-specific attributes: Fiscal year, Bank holidays, Day of week names
--   - Business calendar: Working days, weekend flags
--   - ISO week numbers for week-based reporting
-- =============================================================================
-- UK Fiscal Year:
--   - UK tax year runs April 6th to April 5th (next year)
--   - FY 2024/25 = April 6, 2024 to April 5, 2025
-- =============================================================================
-- UK Bank Holidays (Fixed and Moveable):
--   Fixed: Christmas Day, Boxing Day, New Year's Day
--   Moveable: Easter, May Day, Spring Bank Holiday, Summer Bank Holiday
-- =============================================================================
-- Dependencies:
--   Upstream:   None (self-contained, generates dates)
--   Downstream: All fact tables use DATE_KEY foreign key
-- =============================================================================

CREATE OR REPLACE PROCEDURE TECHTREND_DB.DOMAIN.PRC_LOAD_DIM_DATE(
    p_start_date DATE DEFAULT '2024-01-01',
    p_end_date DATE DEFAULT '2028-12-31'
)
RETURNS STRING
LANGUAGE SQL
EXECUTE AS CALLER
AS
$$
DECLARE
    v_rows_inserted INTEGER DEFAULT 0;
    v_start_ts TIMESTAMP_NTZ;
    v_end_ts TIMESTAMP_NTZ;
BEGIN
    v_start_ts := CURRENT_TIMESTAMP();

    CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
        'INFO',
        'Started DIM_DATE load for ' || p_start_date || ' to ' || p_end_date,
        'PRC_LOAD_DIM_DATE'
    );

    -- ==========================================================================
    -- TRUNCATE AND RELOAD (SCD Type 0 - Fixed Dimension)
    -- ==========================================================================
    -- Date dimension is static - truncate and reload is simpler than merge
    TRUNCATE TABLE TECHTREND_DB.DOMAIN.DIM_DATE;

    -- ==========================================================================
    -- GENERATE DATE SEQUENCE AND ATTRIBUTES
    -- ==========================================================================
    INSERT INTO TECHTREND_DB.DOMAIN.DIM_DATE (
        DATE_KEY,
        FULL_DATE,
        DAY_OF_WEEK,
        DAY_OF_WEEK_NAME,
        DAY_OF_WEEK_NAME_SHORT,
        DAY_OF_MONTH,
        DAY_OF_YEAR,
        WEEK_OF_YEAR,
        ISO_WEEK,
        MONTH,
        MONTH_NAME,
        MONTH_NAME_SHORT,
        QUARTER,
        YEAR,
        YEAR_MONTH,
        YEAR_QUARTER,
        IS_WEEKEND,
        IS_WEEKDAY,
        IS_UK_BANK_HOLIDAY,
        UK_BANK_HOLIDAY_NAME,
        UK_FISCAL_YEAR,
        UK_FISCAL_QUARTER,
        FIRST_DAY_OF_MONTH,
        LAST_DAY_OF_MONTH,
        FIRST_DAY_OF_QUARTER,
        LAST_DAY_OF_QUARTER,
        FIRST_DAY_OF_YEAR,
        LAST_DAY_OF_YEAR,
        WEEK_START_DATE,
        WEEK_END_DATE,
        MONTH_START_DATE,
        MONTH_END_DATE
    )
    WITH date_range AS (
        -- Generate sequence of dates using Snowflake generator
        SELECT
            DATEADD('day', SEQ4(), p_start_date)::DATE AS full_date
        FROM TABLE(GENERATOR(ROWCOUNT => DATEDIFF('day', p_start_date, p_end_date) + 1))
    )
    SELECT
        -- DATE_KEY: Integer in YYYYMMDD format (e.g., 20260216)
        TO_NUMBER(TO_CHAR(full_date, 'YYYYMMDD')) AS DATE_KEY,

        -- Full date
        full_date AS FULL_DATE,

        -- Day attributes
        DAYOFWEEK(full_date) AS DAY_OF_WEEK,  -- 0=Sunday, 6=Saturday
        DAYNAME(full_date) AS DAY_OF_WEEK_NAME,
        CASE DAYOFWEEK(full_date)
            WHEN 0 THEN 'Sun'
            WHEN 1 THEN 'Mon'
            WHEN 2 THEN 'Tue'
            WHEN 3 THEN 'Wed'
            WHEN 4 THEN 'Thu'
            WHEN 5 THEN 'Fri'
            WHEN 6 THEN 'Sat'
        END AS DAY_OF_WEEK_NAME_SHORT,
        DAYOFMONTH(full_date) AS DAY_OF_MONTH,
        DAYOFYEAR(full_date) AS DAY_OF_YEAR,

        -- Week attributes
        WEEKOFYEAR(full_date) AS WEEK_OF_YEAR,
        WEEKISO(full_date) AS ISO_WEEK,

        -- Month attributes
        MONTH(full_date) AS MONTH,
        MONTHNAME(full_date) AS MONTH_NAME,
        LEFT(MONTHNAME(full_date), 3) AS MONTH_NAME_SHORT,

        -- Quarter and year
        QUARTER(full_date) AS QUARTER,
        YEAR(full_date) AS YEAR,
        TO_CHAR(full_date, 'YYYY-MM') AS YEAR_MONTH,
        CONCAT(YEAR(full_date), '-Q', QUARTER(full_date)) AS YEAR_QUARTER,

        -- Weekend/weekday flags
        CASE WHEN DAYOFWEEK(full_date) IN (0, 6) THEN TRUE ELSE FALSE END AS IS_WEEKEND,
        CASE WHEN DAYOFWEEK(full_date) BETWEEN 1 AND 5 THEN TRUE ELSE FALSE END AS IS_WEEKDAY,

        -- UK Bank Holidays (simplified - key holidays only)
        CASE
            -- New Year's Day (or substitute if weekend)
            WHEN (MONTH(full_date) = 1 AND DAY(full_date) = 1)
                 OR (MONTH(full_date) = 1 AND DAY(full_date) = 2 AND DAYOFWEEK(full_date) = 1)
                 OR (MONTH(full_date) = 1 AND DAY(full_date) = 3 AND DAYOFWEEK(full_date) = 1)
                THEN TRUE
            -- Christmas Day (25 Dec)
            WHEN MONTH(full_date) = 12 AND DAY(full_date) = 25 THEN TRUE
            -- Boxing Day (26 Dec)
            WHEN MONTH(full_date) = 12 AND DAY(full_date) = 26 THEN TRUE
            -- Christmas substitute days
            WHEN MONTH(full_date) = 12 AND DAY(full_date) = 27 AND DAYOFWEEK(full_date) IN (1, 2) THEN TRUE
            WHEN MONTH(full_date) = 12 AND DAY(full_date) = 28 AND DAYOFWEEK(full_date) IN (1, 2) THEN TRUE
            ELSE FALSE
        END AS IS_UK_BANK_HOLIDAY,

        -- Holiday name
        CASE
            WHEN MONTH(full_date) = 1 AND DAY(full_date) = 1 THEN 'New Year''s Day'
            WHEN MONTH(full_date) = 1 AND DAY(full_date) = 2 AND DAYOFWEEK(full_date) = 1 THEN 'New Year''s Day (substitute)'
            WHEN MONTH(full_date) = 1 AND DAY(full_date) = 3 AND DAYOFWEEK(full_date) = 1 THEN 'New Year''s Day (substitute)'
            WHEN MONTH(full_date) = 12 AND DAY(full_date) = 25 THEN 'Christmas Day'
            WHEN MONTH(full_date) = 12 AND DAY(full_date) = 26 THEN 'Boxing Day'
            WHEN MONTH(full_date) = 12 AND DAY(full_date) = 27 AND DAYOFWEEK(full_date) IN (1, 2) THEN 'Christmas (substitute)'
            WHEN MONTH(full_date) = 12 AND DAY(full_date) = 28 AND DAYOFWEEK(full_date) IN (1, 2) THEN 'Boxing Day (substitute)'
            ELSE NULL
        END AS UK_BANK_HOLIDAY_NAME,

        -- UK Fiscal Year (April 6 to April 5)
        CASE
            WHEN MONTH(full_date) < 4 THEN YEAR(full_date) - 1
            WHEN MONTH(full_date) = 4 AND DAY(full_date) < 6 THEN YEAR(full_date) - 1
            ELSE YEAR(full_date)
        END AS UK_FISCAL_YEAR,

        -- UK Fiscal Quarter
        CASE
            WHEN MONTH(full_date) IN (4, 5, 6) OR (MONTH(full_date) = 4 AND DAY(full_date) >= 6) THEN 1
            WHEN MONTH(full_date) IN (7, 8, 9) THEN 2
            WHEN MONTH(full_date) IN (10, 11, 12) THEN 3
            WHEN MONTH(full_date) IN (1, 2, 3) OR (MONTH(full_date) = 4 AND DAY(full_date) < 6) THEN 4
        END AS UK_FISCAL_QUARTER,

        -- Month boundaries
        DATE_TRUNC('month', full_date)::DATE AS FIRST_DAY_OF_MONTH,
        LAST_DAY(full_date)::DATE AS LAST_DAY_OF_MONTH,

        -- Quarter boundaries
        DATE_TRUNC('quarter', full_date)::DATE AS FIRST_DAY_OF_QUARTER,
        DATEADD('day', -1, DATEADD('quarter', 1, DATE_TRUNC('quarter', full_date)))::DATE AS LAST_DAY_OF_QUARTER,

        -- Year boundaries
        DATE_TRUNC('year', full_date)::DATE AS FIRST_DAY_OF_YEAR,
        DATE_FROM_PARTS(YEAR(full_date), 12, 31) AS LAST_DAY_OF_YEAR,

        -- Week boundaries (Monday to Sunday)
        DATE_TRUNC('week', full_date)::DATE AS WEEK_START_DATE,
        DATEADD('day', 6, DATE_TRUNC('week', full_date))::DATE AS WEEK_END_DATE,

        -- Month boundaries (repeated for convenience)
        DATE_TRUNC('month', full_date)::DATE AS MONTH_START_DATE,
        LAST_DAY(full_date)::DATE AS MONTH_END_DATE

    FROM date_range;

    v_rows_inserted := SQLROWCOUNT;

    v_end_ts := CURRENT_TIMESTAMP();

    CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
        'INFO',
        'Completed DIM_DATE load. Rows: ' || v_rows_inserted ||
        ', Duration: ' || DATEDIFF('second', v_start_ts, v_end_ts) || 's',
        'PRC_LOAD_DIM_DATE'
    );

    RETURN 'SUCCESS: Loaded ' || v_rows_inserted || ' date records';

EXCEPTION
    WHEN OTHER THEN
        CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
            'ERROR',
            'Failed DIM_DATE load: ' || SQLERRM,
            'PRC_LOAD_DIM_DATE'
        );
        RETURN 'ERROR: ' || SQLERRM;
END;
$$;

-- =============================================================================
-- USAGE EXAMPLES
-- =============================================================================

-- Load standard 5-year range (2024-2028)
-- CALL TECHTREND_DB.DOMAIN.PRC_LOAD_DIM_DATE();

-- Load custom date range
-- CALL TECHTREND_DB.DOMAIN.PRC_LOAD_DIM_DATE('2020-01-01', '2030-12-31');

-- =============================================================================
-- VERIFICATION QUERIES
-- =============================================================================

-- Check date range loaded
-- SELECT
--     MIN(FULL_DATE) AS first_date,
--     MAX(FULL_DATE) AS last_date,
--     COUNT(*) AS total_days
-- FROM TECHTREND_DB.DOMAIN.DIM_DATE;

-- Verify UK fiscal year calculation
-- SELECT
--     FULL_DATE,
--     YEAR,
--     UK_FISCAL_YEAR,
--     UK_FISCAL_QUARTER
-- FROM TECHTREND_DB.DOMAIN.DIM_DATE
-- WHERE MONTH = 4 AND DAY_OF_MONTH BETWEEN 4 AND 7
-- ORDER BY FULL_DATE;
-- -- Expected: April 5 = previous FY, April 6 = new FY

-- Check UK bank holidays
-- SELECT
--     FULL_DATE,
--     DAY_OF_WEEK_NAME,
--     UK_BANK_HOLIDAY_NAME
-- FROM TECHTREND_DB.DOMAIN.DIM_DATE
-- WHERE IS_UK_BANK_HOLIDAY = TRUE
-- ORDER BY FULL_DATE;

-- Verify week boundaries
-- SELECT
--     FULL_DATE,
--     DAY_OF_WEEK_NAME,
--     WEEK_START_DATE,
--     WEEK_END_DATE,
--     ISO_WEEK
-- FROM TECHTREND_DB.DOMAIN.DIM_DATE
-- WHERE YEAR = 2026 AND MONTH = 2
-- ORDER BY FULL_DATE
-- LIMIT 10;

-- =============================================================================
-- MAINTENANCE NOTES
-- =============================================================================
-- 1. Run once to populate, then extend annually before year-end
-- 2. Consider adding: Easter (moveable), May/August bank holidays
-- 3. For Easter calculation, use external reference or stored procedure
-- 4. Update bank holidays list for substitute days (when holiday falls on weekend)
-- =============================================================================
