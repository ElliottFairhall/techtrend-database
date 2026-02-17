-- =============================================================================
-- DIM_GEOGRAPHY: Geographic Hierarchy Dimension
-- =============================================================================
-- Purpose:    UK geographic hierarchy for store and customer analysis
-- Pattern:    SCD Type 0 (static reference data)
-- Grain:      One row per geographic location
-- Author:     Elliott Fairhall
-- Created:    2026-01-17
-- =============================================================================
-- Data Modeling Concepts Demonstrated:
--   - Geographic hierarchy (postcode -> city -> county -> region -> country)
--   - UK-specific postal geography
--   - Demographic enrichment for market analysis
--   - Static/reference dimension (no historical tracking needed)
-- =============================================================================

CREATE TABLE IF NOT EXISTS TECHTREND_DB.DOMAIN.DIM_GEOGRAPHY (
    -- Surrogate Key
    GEOGRAPHY_KEY           NUMBER          IDENTITY(1,1) PRIMARY KEY
                            COMMENT 'Surrogate key',

    -- Natural Key
    GEOGRAPHY_ID            NUMBER          NOT NULL UNIQUE
                            COMMENT 'Natural key from source system',

    -- UK Postcode Hierarchy
    POSTCODE_AREA           VARCHAR(4)      NOT NULL
                            COMMENT 'Postcode area (e.g., SW, EC, M, B)',
    POSTCODE_DISTRICT       VARCHAR(6)      NOT NULL
                            COMMENT 'Postcode district (e.g., SW1A, EC1A, M1)',
    POSTCODE_SECTOR         VARCHAR(8)      NULL
                            COMMENT 'Postcode sector (e.g., SW1A 1)',
    POSTCODE_OUTWARD        VARCHAR(4)      NOT NULL
                            COMMENT 'Outward code (first part)',

    -- Administrative Geography
    CITY                    VARCHAR(100)    NOT NULL
                            COMMENT 'City or town name',
    COUNTY                  VARCHAR(100)    NOT NULL
                            COMMENT 'County (ceremonial or administrative)',
    REGION                  VARCHAR(50)     NOT NULL
                            COMMENT 'UK region: London, South East, North West, etc.',
    COUNTRY                 VARCHAR(50)     NOT NULL DEFAULT 'United Kingdom'
                            COMMENT 'Country: England, Scotland, Wales, Northern Ireland',
    NATION                  VARCHAR(50)     NOT NULL DEFAULT 'England'
                            COMMENT 'UK nation for devolution analysis',

    -- Geographic Coordinates
    LATITUDE                NUMBER(9,6)     NULL
                            COMMENT 'Centroid latitude',
    LONGITUDE               NUMBER(9,6)     NULL
                            COMMENT 'Centroid longitude',

    -- Demographics (ONS data for market analysis)
    POPULATION              NUMBER          NULL
                            COMMENT 'Estimated population (from census)',
    HOUSEHOLDS              NUMBER          NULL
                            COMMENT 'Number of households',
    MEDIAN_INCOME_GBP       NUMBER(10,2)    NULL
                            COMMENT 'Median household income (GBP)',
    URBAN_RURAL_CLASS       VARCHAR(20)     NULL
                            COMMENT 'Urban, Suburban, Rural, Remote Rural',
    DEPRIVATION_DECILE      NUMBER(2)       NULL
                            COMMENT 'Index of Multiple Deprivation decile (1=most deprived)',

    -- Market Potential
    TECH_AFFINITY_SCORE     NUMBER(3,1)     NULL
                            COMMENT 'Propensity score for tech purchases (1-10)',
    COMPETITOR_DENSITY      VARCHAR(20)     NULL
                            COMMENT 'Low, Medium, High competitor presence',

    -- Timezone
    TIMEZONE                VARCHAR(50)     NOT NULL DEFAULT 'Europe/London'
                            COMMENT 'IANA timezone identifier',

    -- Audit
    DW_INSERT_TS            TIMESTAMP_NTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP()
                            COMMENT 'Record creation timestamp'
)
COMMENT = 'UK geographic hierarchy dimension with postcode structure, administrative boundaries, and demographic data for market analysis.';

-- Clustering for geographic queries
ALTER TABLE TECHTREND_DB.DOMAIN.DIM_GEOGRAPHY CLUSTER BY (REGION, CITY);

-- Search optimization
ALTER TABLE TECHTREND_DB.DOMAIN.DIM_GEOGRAPHY ADD SEARCH OPTIMIZATION ON EQUALITY(GEOGRAPHY_KEY, GEOGRAPHY_ID, POSTCODE_AREA, CITY);
