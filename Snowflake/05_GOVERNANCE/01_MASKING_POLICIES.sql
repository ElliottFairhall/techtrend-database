-- =============================================================================
-- DATA MASKING POLICIES - Dynamic Data Masking for PII Protection
-- =============================================================================
-- Purpose:    Implement column-level security for sensitive data (PII/PCI)
-- Pattern:    Snowflake Dynamic Data Masking with role-based access
-- Author:     Elliott Fairhall
-- Created:    2026-01-17
-- =============================================================================
-- Data Governance Concepts Demonstrated:
--   - Dynamic Data Masking (DDM) for PII protection
--   - Role-based access control (RBAC)
--   - Partial masking for usability (e.g., last 4 digits)
--   - Full masking for highly sensitive data
--   - SHA-256 tokenisation for analytics on masked data
--   - GDPR/UK DPA compliance patterns
-- =============================================================================

USE SCHEMA TECHTREND_DB.UTILS;

-- =============================================================================
-- MASKING POLICY: Email Address
-- =============================================================================
-- Shows full email to privileged roles, masks to domain-only for others
-- Example: john.smith@example.com -> ***@example.com

CREATE OR REPLACE MASKING POLICY MSK_EMAIL AS (val STRING)
RETURNS STRING ->
    CASE
        WHEN CURRENT_ROLE() IN ('TECHTREND_ADMIN', 'TECHTREND_DATA_STEWARD', 'TECHTREND_CUSTOMER_SERVICE')
            THEN val
        WHEN CURRENT_ROLE() IN ('TECHTREND_ANALYST')
            THEN CONCAT('***@', SPLIT_PART(val, '@', 2))
        ELSE '***@***.***'
    END
COMMENT = 'Masks email addresses. Full access for admins/data stewards, domain-only for analysts, fully masked for others.';

-- =============================================================================
-- MASKING POLICY: Phone Number (UK Format)
-- =============================================================================
-- Shows last 4 digits for customer service, fully masked for others
-- Example: +44 7700 900123 -> +44 **** ***123

CREATE OR REPLACE MASKING POLICY MSK_PHONE AS (val STRING)
RETURNS STRING ->
    CASE
        WHEN CURRENT_ROLE() IN ('TECHTREND_ADMIN', 'TECHTREND_DATA_STEWARD', 'TECHTREND_CUSTOMER_SERVICE')
            THEN val
        WHEN CURRENT_ROLE() IN ('TECHTREND_ANALYST')
            THEN CONCAT(LEFT(val, 4), ' **** ***', RIGHT(REGEXP_REPLACE(val, '[^0-9]', ''), 3))
        ELSE '*** **** ****'
    END
COMMENT = 'Masks UK phone numbers. Last 3 digits visible for analysts, fully masked for others.';

-- =============================================================================
-- MASKING POLICY: Customer Name
-- =============================================================================
-- Shows initials for analysts, full name for privileged roles
-- Example: John Smith -> J. S.

CREATE OR REPLACE MASKING POLICY MSK_CUSTOMER_NAME AS (val STRING)
RETURNS STRING ->
    CASE
        WHEN CURRENT_ROLE() IN ('TECHTREND_ADMIN', 'TECHTREND_DATA_STEWARD', 'TECHTREND_CUSTOMER_SERVICE')
            THEN val
        WHEN CURRENT_ROLE() IN ('TECHTREND_ANALYST')
            THEN CONCAT(
                LEFT(SPLIT_PART(val, ' ', 1), 1), '. ',
                LEFT(SPLIT_PART(val, ' ', 2), 1), '.'
            )
        ELSE '***'
    END
COMMENT = 'Masks customer names to initials for analysts, full name for privileged roles.';

-- =============================================================================
-- MASKING POLICY: Street Address
-- =============================================================================
-- Shows city/postcode only for analysts, full address for privileged

CREATE OR REPLACE MASKING POLICY MSK_ADDRESS_STREET AS (val STRING)
RETURNS STRING ->
    CASE
        WHEN CURRENT_ROLE() IN ('TECHTREND_ADMIN', 'TECHTREND_DATA_STEWARD', 'TECHTREND_CUSTOMER_SERVICE')
            THEN val
        ELSE '*** *** ***'
    END
COMMENT = 'Masks street addresses. Only visible to privileged roles.';

-- =============================================================================
-- MASKING POLICY: UK Postcode
-- =============================================================================
-- Shows outward code (first half) for analysts, full for privileged
-- Example: SW1A 1AA -> SW1A ***

CREATE OR REPLACE MASKING POLICY MSK_POSTCODE AS (val STRING)
RETURNS STRING ->
    CASE
        WHEN CURRENT_ROLE() IN ('TECHTREND_ADMIN', 'TECHTREND_DATA_STEWARD', 'TECHTREND_CUSTOMER_SERVICE')
            THEN val
        WHEN CURRENT_ROLE() IN ('TECHTREND_ANALYST')
            THEN CONCAT(SPLIT_PART(val, ' ', 1), ' ***')
        ELSE '*** ***'
    END
COMMENT = 'Masks UK postcodes to outward code only for analysts.';

-- =============================================================================
-- MASKING POLICY: Payment Card (PCI-DSS Compliance)
-- =============================================================================
-- Shows last 4 digits only (PCI-DSS compliant display)
-- Example: 4111111111111111 -> ************1111

CREATE OR REPLACE MASKING POLICY MSK_CARD_NUMBER AS (val STRING)
RETURNS STRING ->
    CASE
        WHEN CURRENT_ROLE() IN ('TECHTREND_ADMIN', 'TECHTREND_PCI_ADMIN')
            THEN val
        ELSE CONCAT('************', RIGHT(val, 4))
    END
COMMENT = 'Masks payment card numbers to last 4 digits (PCI-DSS compliant).';

-- =============================================================================
-- MASKING POLICY: National Insurance Number (UK)
-- =============================================================================
-- Fully masked for all except HR/Payroll
-- Example: AB123456C -> **********

CREATE OR REPLACE MASKING POLICY MSK_NI_NUMBER AS (val STRING)
RETURNS STRING ->
    CASE
        WHEN CURRENT_ROLE() IN ('TECHTREND_ADMIN', 'TECHTREND_HR', 'TECHTREND_PAYROLL')
            THEN val
        ELSE '**********'
    END
COMMENT = 'Fully masks UK National Insurance numbers. Only visible to HR/Payroll.';

-- =============================================================================
-- MASKING POLICY: Tokenisation for Analytics
-- =============================================================================
-- Returns SHA-256 hash for consistent analytics without revealing PII
-- Allows grouping/counting by masked value

CREATE OR REPLACE MASKING POLICY MSK_TOKENISE AS (val STRING)
RETURNS STRING ->
    CASE
        WHEN CURRENT_ROLE() IN ('TECHTREND_ADMIN', 'TECHTREND_DATA_STEWARD')
            THEN val
        ELSE SHA2(val, 256)
    END
COMMENT = 'Tokenises values using SHA-256 for analytics while protecting PII.';

-- =============================================================================
-- APPLY MASKING POLICIES TO TABLES
-- =============================================================================

-- ODS Customer Table
ALTER TABLE IF EXISTS TECHTREND_DB.ODS.ODS_CUSTOMER MODIFY COLUMN
    NAME SET MASKING POLICY MSK_CUSTOMER_NAME,
    EMAIL SET MASKING POLICY MSK_EMAIL,
    PHONE SET MASKING POLICY MSK_PHONE,
    ADDRESS_STREET SET MASKING POLICY MSK_ADDRESS_STREET,
    ADDRESS_POSTCODE SET MASKING POLICY MSK_POSTCODE;

-- DIM_CUSTOMER
ALTER TABLE IF EXISTS TECHTREND_DB.DOMAIN.DIM_CUSTOMER MODIFY COLUMN
    CUSTOMER_NAME SET MASKING POLICY MSK_CUSTOMER_NAME,
    EMAIL SET MASKING POLICY MSK_EMAIL,
    PHONE SET MASKING POLICY MSK_PHONE,
    ADDRESS_STREET SET MASKING POLICY MSK_ADDRESS_STREET,
    ADDRESS_POSTCODE SET MASKING POLICY MSK_POSTCODE;

-- ODS Staff Table (employee PII)
ALTER TABLE IF EXISTS TECHTREND_DB.ODS.ODS_STAFF MODIFY COLUMN
    STAFF_FIRST_NAME SET MASKING POLICY MSK_CUSTOMER_NAME,
    STAFF_LAST_NAME SET MASKING POLICY MSK_CUSTOMER_NAME;

-- DIM_STAFF
ALTER TABLE IF EXISTS TECHTREND_DB.DOMAIN.DIM_STAFF MODIFY COLUMN
    FIRST_NAME SET MASKING POLICY MSK_CUSTOMER_NAME,
    LAST_NAME SET MASKING POLICY MSK_CUSTOMER_NAME,
    CONTACT_EMAIL SET MASKING POLICY MSK_EMAIL,
    CONTACT_PHONE SET MASKING POLICY MSK_PHONE;

-- =============================================================================
-- VERIFICATION QUERIES
-- =============================================================================
-- Run these to verify masking policies are applied correctly

-- Check masking policies on a table
-- SELECT * FROM TABLE(INFORMATION_SCHEMA.POLICY_REFERENCES(
--     POLICY_NAME => 'TECHTREND_DB.UTILS.MSK_EMAIL'
-- ));

-- Test masking as different roles
-- USE ROLE TECHTREND_ANALYST;
-- SELECT CUSTOMER_NAME, EMAIL, PHONE FROM TECHTREND_DB.DOMAIN.DIM_CUSTOMER LIMIT 5;
