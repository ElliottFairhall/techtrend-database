-- =============================================================================
-- FCT_TIMESHEET: Staff Timesheet/Payroll Fact Table
-- =============================================================================
-- Purpose:    Track staff working hours and payroll costs
-- Grain:      One row per shift (clock in/out pair)
-- Author:     Elliott Fairhall
-- Created:    2026-01-17
-- =============================================================================
-- Data Modeling Concepts Demonstrated:
--   - Transaction fact table (event-based on shift)
--   - Time-based measures (hours, minutes)
--   - Derived measures (overtime, variances)
--   - Payroll cost accumulation
--   - Schedule variance tracking
-- =============================================================================

CREATE TABLE IF NOT EXISTS TECHTREND_DB.DOMAIN.FCT_TIMESHEET (
    -- Surrogate Key
    TIMESHEET_KEY           NUMBER          IDENTITY(1,1) PRIMARY KEY
                            COMMENT 'Surrogate key',

    -- Degenerate Dimension
    TIMESHEET_ID            NUMBER          NOT NULL
                            COMMENT 'Source timesheet record ID',

    -- Foreign Keys to Dimensions
    WORK_DATE_KEY           NUMBER(8)       NOT NULL
                            COMMENT 'FK to DIM_DATE - date of shift',
    STAFF_KEY               NUMBER          NOT NULL
                            COMMENT 'FK to DIM_STAFF',
    STORE_KEY               NUMBER          NOT NULL
                            COMMENT 'FK to DIM_STORE - location worked',

    -- Time Attributes (not measures, but descriptive)
    CLOCK_IN_TIME           TIME            NOT NULL
                            COMMENT 'Actual clock in time',
    CLOCK_OUT_TIME          TIME            NOT NULL
                            COMMENT 'Actual clock out time',
    CLOCK_IN_DATETIME       TIMESTAMP_NTZ   NOT NULL
                            COMMENT 'Full datetime of clock in',
    CLOCK_OUT_DATETIME      TIMESTAMP_NTZ   NOT NULL
                            COMMENT 'Full datetime of clock out',

    -- Scheduled Times (for variance calculation)
    SCHEDULED_START         TIME            NULL
                            COMMENT 'Scheduled shift start time',
    SCHEDULED_END           TIME            NULL
                            COMMENT 'Scheduled shift end time',
    SCHEDULED_HOURS         NUMBER(4,2)     NULL
                            COMMENT 'Scheduled hours for shift',

    -- Measures - Duration (additive)
    HOURS_WORKED            NUMBER(5,2)     NOT NULL
                            COMMENT 'Total hours worked (clock out - clock in - breaks)',
    HOURS_REGULAR           NUMBER(5,2)     NOT NULL
                            COMMENT 'Regular hours (up to 8 per day)',
    HOURS_OVERTIME          NUMBER(5,2)     NOT NULL DEFAULT 0
                            COMMENT 'Overtime hours (beyond 8)',
    HOURS_DOUBLE_TIME       NUMBER(5,2)     NOT NULL DEFAULT 0
                            COMMENT 'Double time hours (bank holidays, etc.)',
    BREAK_MINUTES           NUMBER          NOT NULL DEFAULT 0
                            COMMENT 'Unpaid break time in minutes',
    GROSS_MINUTES           NUMBER          NOT NULL
                            COMMENT 'Total minutes between clock in/out',

    -- Measures - Pay Rates
    HOURLY_RATE             NUMBER(10,2)    NOT NULL
                            COMMENT 'Standard hourly rate for this shift (GBP)',
    OVERTIME_RATE           NUMBER(10,2)    NULL
                            COMMENT 'Overtime rate (typically 1.5x)',
    DOUBLE_TIME_RATE        NUMBER(10,2)    NULL
                            COMMENT 'Double time rate (typically 2x)',

    -- Measures - Pay Amounts (additive)
    REGULAR_PAY             NUMBER(10,2)    NOT NULL
                            COMMENT 'Regular hours * hourly rate (GBP)',
    OVERTIME_PAY            NUMBER(10,2)    NOT NULL DEFAULT 0
                            COMMENT 'Overtime hours * overtime rate (GBP)',
    DOUBLE_TIME_PAY         NUMBER(10,2)    NOT NULL DEFAULT 0
                            COMMENT 'Double time hours * double time rate (GBP)',
    TOTAL_PAY               NUMBER(10,2)    NOT NULL
                            COMMENT 'Sum of all pay components (GBP)',

    -- Measures - Variance (for schedule adherence)
    MINUTES_LATE            NUMBER          DEFAULT 0
                            COMMENT 'Minutes late vs scheduled start (positive = late)',
    MINUTES_EARLY_LEAVE     NUMBER          DEFAULT 0
                            COMMENT 'Minutes early vs scheduled end (positive = early)',
    HOURS_VARIANCE          NUMBER(5,2)     NULL
                            COMMENT 'Actual - scheduled hours (positive = extra)',

    -- Shift Classification
    SHIFT_TYPE              VARCHAR(20)     NOT NULL DEFAULT 'Regular'
                            COMMENT 'Regular, Overtime, Bank Holiday, Training',
    IS_BANK_HOLIDAY         BOOLEAN         NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if worked on UK bank holiday',
    IS_WEEKEND              BOOLEAN         NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if Saturday or Sunday',
    IS_NIGHT_SHIFT          BOOLEAN         NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if overnight shift',

    -- Status
    IS_APPROVED             BOOLEAN         NOT NULL DEFAULT FALSE
                            COMMENT 'TRUE if approved by manager',
    APPROVED_BY_STAFF_KEY   NUMBER          NULL
                            COMMENT 'FK to DIM_STAFF - approving manager',
    APPROVED_TS             TIMESTAMP_NTZ   NULL
                            COMMENT 'When approved',

    -- Audit
    SOURCE_SYSTEM           VARCHAR(50)     NOT NULL DEFAULT 'TECHTREND_TIMEKEEPING'
                            COMMENT 'Source system identifier',
    DW_INSERT_TS            TIMESTAMP_NTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP()
                            COMMENT 'Record creation timestamp',

    -- Constraints
    CONSTRAINT FK_TIMESHEET_DATE FOREIGN KEY (WORK_DATE_KEY)
        REFERENCES TECHTREND_DB.DOMAIN.DIM_DATE(DATE_KEY),
    CONSTRAINT FK_TIMESHEET_STAFF FOREIGN KEY (STAFF_KEY)
        REFERENCES TECHTREND_DB.DOMAIN.DIM_STAFF(STAFF_KEY),
    CONSTRAINT FK_TIMESHEET_STORE FOREIGN KEY (STORE_KEY)
        REFERENCES TECHTREND_DB.DOMAIN.DIM_STORE(STORE_KEY)
)
COMMENT = 'Staff timesheet fact table. Tracks shifts, hours worked, and payroll costs at shift-level grain.';

-- Clustering for payroll queries
ALTER TABLE TECHTREND_DB.DOMAIN.FCT_TIMESHEET CLUSTER BY (WORK_DATE_KEY, STAFF_KEY);

-- Search optimization
ALTER TABLE TECHTREND_DB.DOMAIN.FCT_TIMESHEET ADD SEARCH OPTIMIZATION ON EQUALITY(TIMESHEET_KEY, STAFF_KEY);
