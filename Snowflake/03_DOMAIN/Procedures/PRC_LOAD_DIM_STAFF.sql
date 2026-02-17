-- =============================================================================
-- PROCEDURE: TECHTREND_DB.DOMAIN.PRC_LOAD_DIM_STAFF
-- =============================================================================
-- Purpose:    Load DIM_STAFF dimension with SCD Type 2 history tracking
-- Layer:      03_DOMAIN (Dimensional Model)
-- Pattern:    Slowly Changing Dimension Type 2 (Employment History)
-- Author:     Elliott Fairhall
-- Created:    2026-02-16
-- Modified:   2026-02-16
-- =============================================================================
-- SCD Type 2 Methodology:
--   Track position changes, pay rate changes, and manager changes
--   Critical for HR analytics and historical payroll calculations
-- =============================================================================
-- Tracked Attributes (Changes Trigger New Version):
--   Employment:
--     - POSITION (promotions, role changes)
--     - MANAGER_STAFF_ID (manager changes)
--     - HOURLY_RATE (pay rises)
--     - EMPLOYMENT_TYPE (Full-time ↔ Part-time ↔ Contract)
--   Location:
--     - STORE_ID (store transfers)
-- =============================================================================
-- Non-Tracked Attributes (SCD Type 1 - Overwrite):
--   - CONTACT_PHONE, CONTACT_EMAIL (contact updates don't need history)
--   - EMERGENCY_CONTACT (PII, no history needed)
-- =============================================================================
-- Dependencies:
--   Upstream:   TECHTREND_DB.ODS.ODS_STAFF
--   Downstream: TECHTREND_DB.DOMAIN.FCT_TIMESHEET (uses STAFF_KEY)
-- =============================================================================

CREATE OR REPLACE PROCEDURE TECHTREND_DB.DOMAIN.PRC_LOAD_DIM_STAFF()
RETURNS STRING
LANGUAGE SQL
EXECUTE AS CALLER
AS
$$
DECLARE
    v_rows_inserted INTEGER DEFAULT 0;
    v_rows_updated INTEGER DEFAULT 0;
    v_rows_expired INTEGER DEFAULT 0;
    v_start_ts TIMESTAMP_NTZ;
    v_end_ts TIMESTAMP_NTZ;
BEGIN
    v_start_ts := CURRENT_TIMESTAMP();

    CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
        'INFO',
        'Started DIM_STAFF SCD Type 2 load',
        'PRC_LOAD_DIM_STAFF'
    );

    -- ==========================================================================
    -- STEP 1: EXPIRE CHANGED STAFF RECORDS (SCD Type 2)
    -- ==========================================================================
    UPDATE TECHTREND_DB.DOMAIN.DIM_STAFF tgt
    SET
        EFFECTIVE_TO = CURRENT_TIMESTAMP(),
        IS_CURRENT = FALSE,
        DW_UPDATE_TS = CURRENT_TIMESTAMP()
    WHERE tgt.IS_CURRENT = TRUE
      AND tgt.STAFF_ID IN (
          SELECT src.STAFF_ID
          FROM TECHTREND_DB.ODS.ODS_STAFF src
          JOIN TECHTREND_DB.DOMAIN.DIM_STAFF dim
            ON src.STAFF_ID = dim.STAFF_ID
           AND dim.IS_CURRENT = TRUE
          WHERE src.MD5_HASH <> dim.MD5_HASH
      );

    v_rows_expired := SQLROWCOUNT;

    CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
        'INFO',
        'Expired ' || v_rows_expired || ' changed staff versions',
        'PRC_LOAD_DIM_STAFF'
    );

    -- ==========================================================================
    -- STEP 2: INSERT NEW VERSIONS FOR CHANGED STAFF
    -- ==========================================================================
    INSERT INTO TECHTREND_DB.DOMAIN.DIM_STAFF (
        STAFF_ID,
        FIRST_NAME,
        LAST_NAME,
        POSITION,
        STORE_ID,
        MANAGER_STAFF_ID,
        HOURLY_RATE,
        EMPLOYMENT_TYPE,
        HIRE_DATE,
        TERMINATION_DATE,
        IS_ACTIVE,
        EFFECTIVE_FROM,
        EFFECTIVE_TO,
        IS_CURRENT,
        SOURCE_SYSTEM,
        MD5_HASH,
        DW_INSERT_TS,
        DW_UPDATE_TS
    )
    SELECT
        src.STAFF_ID,
        src.STAFF_FIRST_NAME,
        src.STAFF_LAST_NAME,
        src.POSITION,
        src.STORE_ID,
        src.MANAGER_STAFF_ID,
        src.HOURLY_RATE,
        src.EMPLOYMENT_TYPE,
        old.HIRE_DATE,  -- Preserve original hire date
        src.TERMINATION_DATE,
        CASE WHEN src.TERMINATION_DATE IS NULL THEN TRUE ELSE FALSE END AS IS_ACTIVE,
        CURRENT_TIMESTAMP() AS EFFECTIVE_FROM,
        NULL AS EFFECTIVE_TO,
        TRUE AS IS_CURRENT,
        'TECHTREND_OLTP' AS SOURCE_SYSTEM,
        src.MD5_HASH,
        CURRENT_TIMESTAMP() AS DW_INSERT_TS,
        CURRENT_TIMESTAMP() AS DW_UPDATE_TS
    FROM TECHTREND_DB.ODS.ODS_STAFF src
    LEFT JOIN TECHTREND_DB.DOMAIN.DIM_STAFF old
        ON src.STAFF_ID = old.STAFF_ID
       AND old.EFFECTIVE_TO IS NOT NULL
       AND old.EFFECTIVE_TO = (
           SELECT MAX(EFFECTIVE_TO)
           FROM TECHTREND_DB.DOMAIN.DIM_STAFF sub
           WHERE sub.STAFF_ID = src.STAFF_ID
             AND sub.EFFECTIVE_TO IS NOT NULL
       )
    WHERE src.STAFF_ID IN (
        SELECT STAFF_ID
        FROM TECHTREND_DB.DOMAIN.DIM_STAFF
        WHERE EFFECTIVE_TO IS NOT NULL
          AND EFFECTIVE_TO >= v_start_ts
    );

    v_rows_updated := SQLROWCOUNT;

    CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
        'INFO',
        'Inserted ' || v_rows_updated || ' new versions for changed staff',
        'PRC_LOAD_DIM_STAFF'
    );

    -- ==========================================================================
    -- STEP 3: INSERT BRAND NEW STAFF
    -- ==========================================================================
    INSERT INTO TECHTREND_DB.DOMAIN.DIM_STAFF (
        STAFF_ID,
        FIRST_NAME,
        LAST_NAME,
        POSITION,
        STORE_ID,
        MANAGER_STAFF_ID,
        HOURLY_RATE,
        EMPLOYMENT_TYPE,
        HIRE_DATE,
        TERMINATION_DATE,
        IS_ACTIVE,
        EFFECTIVE_FROM,
        EFFECTIVE_TO,
        IS_CURRENT,
        SOURCE_SYSTEM,
        MD5_HASH,
        DW_INSERT_TS,
        DW_UPDATE_TS
    )
    SELECT
        src.STAFF_ID,
        src.STAFF_FIRST_NAME,
        src.STAFF_LAST_NAME,
        src.POSITION,
        src.STORE_ID,
        src.MANAGER_STAFF_ID,
        src.HOURLY_RATE,
        src.EMPLOYMENT_TYPE,
        src.HIRE_DATE,
        src.TERMINATION_DATE,
        CASE WHEN src.TERMINATION_DATE IS NULL THEN TRUE ELSE FALSE END AS IS_ACTIVE,
        CURRENT_TIMESTAMP() AS EFFECTIVE_FROM,
        NULL AS EFFECTIVE_TO,
        TRUE AS IS_CURRENT,
        'TECHTREND_OLTP' AS SOURCE_SYSTEM,
        src.MD5_HASH,
        CURRENT_TIMESTAMP() AS DW_INSERT_TS,
        CURRENT_TIMESTAMP() AS DW_UPDATE_TS
    FROM TECHTREND_DB.ODS.ODS_STAFF src
    WHERE NOT EXISTS (
        SELECT 1
        FROM TECHTREND_DB.DOMAIN.DIM_STAFF dim
        WHERE dim.STAFF_ID = src.STAFF_ID
    );

    v_rows_inserted := SQLROWCOUNT;

    CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
        'INFO',
        'Inserted ' || v_rows_inserted || ' brand new staff members',
        'PRC_LOAD_DIM_STAFF'
    );

    -- ==========================================================================
    -- COMPLETION
    -- ==========================================================================
    v_end_ts := CURRENT_TIMESTAMP();

    CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
        'INFO',
        'Completed DIM_STAFF load. New: ' || v_rows_inserted ||
        ', Changed: ' || v_rows_updated ||
        ', Duration: ' || DATEDIFF('second', v_start_ts, v_end_ts) || 's',
        'PRC_LOAD_DIM_STAFF'
    );

    RETURN 'SUCCESS: Loaded ' || v_rows_inserted || ' new staff, ' ||
           'updated ' || v_rows_updated || ' changed staff';

EXCEPTION
    WHEN OTHER THEN
        CALL TECHTREND_DB.UTILS.UTL_LOG_EVENT(
            'ERROR',
            'Failed DIM_STAFF load: ' || SQLERRM,
            'PRC_LOAD_DIM_STAFF'
        );
        RETURN 'ERROR: ' || SQLERRM;
END;
$$;

-- USAGE: CALL TECHTREND_DB.DOMAIN.PRC_LOAD_DIM_STAFF();
