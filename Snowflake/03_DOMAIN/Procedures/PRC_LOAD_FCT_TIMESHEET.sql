-- =============================================================================
-- PROCEDURE: TECHTREND_DB.DOMAIN.PRC_LOAD_FCT_TIMESHEET
-- =============================================================================
-- Purpose:    Load FCT_TIMESHEET fact table with staff hours and payroll
-- Layer:      03_DOMAIN (Dimensional Model)
-- Pattern:    Transaction Fact Load (Shift Records)
-- Author:     Elliott Fairhall
-- Created:    2026-02-16
-- =============================================================================

CREATE OR REPLACE PROCEDURE TECHTREND_DB.DOMAIN.PRC_LOAD_FCT_TIMESHEET()
RETURNS STRING
LANGUAGE SQL
EXECUTE AS CALLER
AS
$$
DECLARE
    v_rows_inserted INTEGER DEFAULT 0;
    v_start_ts TIMESTAMP_NTZ;
BEGIN
    v_start_ts := CURRENT_TIMESTAMP();

    CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
        'INFO',
        'Started FCT_TIMESHEET load',
        'PRC_LOAD_FCT_TIMESHEET'
    );

    INSERT INTO TECHTREND_DB.DOMAIN.FCT_TIMESHEET (
        STAFF_KEY,
        STORE_KEY,
        SHIFT_DATE_KEY,
        TIMESHEET_ID,
        SHIFT_START_TIME,
        SHIFT_END_TIME,
        HOURS_WORKED,
        HOURLY_RATE,
        GROSS_PAY,
        DW_INSERT_TS
    )
    SELECT
        dst.STAFF_KEY,
        ds.STORE_KEY,
        dd.DATE_KEY AS SHIFT_DATE_KEY,
        ts.TIMESHEET_ID,
        ts.SHIFT_START,
        ts.SHIFT_END,
        ts.HOURS_WORKED,
        dst.HOURLY_RATE,
        ts.HOURS_WORKED * dst.HOURLY_RATE AS GROSS_PAY,
        CURRENT_TIMESTAMP() AS DW_INSERT_TS
    FROM TECHTREND_DB.ODS.ODS_TIMESHEET ts
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_STAFF dst
        ON ts.STAFF_ID = dst.STAFF_ID
       AND ts.SHIFT_DATE >= dst.EFFECTIVE_FROM
       AND (ts.SHIFT_DATE < dst.EFFECTIVE_TO OR dst.EFFECTIVE_TO IS NULL)
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_STORE ds
        ON ts.STORE_ID = ds.STORE_ID
    INNER JOIN TECHTREND_DB.DOMAIN.DIM_DATE dd
        ON dd.FULL_DATE = ts.SHIFT_DATE
    WHERE NOT EXISTS (
        SELECT 1
        FROM TECHTREND_DB.DOMAIN.FCT_TIMESHEET ft
        WHERE ft.TIMESHEET_ID = ts.TIMESHEET_ID
    );

    v_rows_inserted := SQLROWCOUNT;

    CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
        'INFO',
        'Completed FCT_TIMESHEET load. Rows: ' || v_rows_inserted,
        'PRC_LOAD_FCT_TIMESHEET'
    );

    RETURN 'SUCCESS: Loaded ' || v_rows_inserted || ' timesheet records';

EXCEPTION
    WHEN OTHER THEN
        CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
            'ERROR',
            'Failed FCT_TIMESHEET load: ' || SQLERRM,
            'PRC_LOAD_FCT_TIMESHEET'
        );
        RETURN 'ERROR: ' || SQLERRM;
END;
$$;
