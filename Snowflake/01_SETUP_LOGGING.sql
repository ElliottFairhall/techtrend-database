-- Create Event Table for Telemetry
CREATE EVENT TABLE IF NOT EXISTS TECHTREND_EVENTS;

-- Associate Event Table with the Account (an account-level setting; needs ACCOUNTADMIN or a role granted the
-- privilege). Left commented out so that the scripts do not run as ACCOUNTADMIN by default.
-- ALTER ACCOUNT SET EVENT_TABLE = TECHTREND_DB.PUBLIC.TECHTREND_EVENTS;

-- Set Log Level for the Database
ALTER DATABASE TECHTREND_DB SET LOG_LEVEL = INFO;
