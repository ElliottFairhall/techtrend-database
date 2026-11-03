# TechTrend Database

[![Snowflake](https://img.shields.io/badge/Snowflake-Cloud%20Data%20Platform-29B5E8?style=flat&logo=snowflake)](https://www.snowflake.com/)
[![SQL](https://img.shields.io/badge/SQL-Snowflake%20Dialect-lightgrey)](https://docs.snowflake.com/)
[![Status](https://img.shields.io/badge/Status-Production--Ready-success)](https://github.com/ElliottFairhall/techtrend-database)

A production-grade Snowflake Cloud Data Platform for TechTrend, a UK-based technology retail chain. The platform
implements a full medallion architecture with dimensional modelling, SCD Type 2 history tracking, ETL orchestration, a
business intelligence layer, and a data governance framework.

______________________________________________________________________

## Features

- **Medallion Architecture** - Three-layer design: Staging (raw landing), ODS (operational store), and Domain
  (analytics)
- **Dimensional Model** - 8 dimensions and 4 fact tables following Kimball methodology with a 6-dimension star schema
- **SCD Type 2** - Full history tracking for customers, products, and staff with point-in-time accuracy
- **ETL Orchestration** - Master procedure running a 4-phase sequential pipeline with comprehensive error handling
- **Business Intelligence Layer** - 5 analytical views covering sales, customer 360, store performance, product
  analytics, and loyalty
- **Data Quality Framework** - 25+ automated validation rules across 6 quality dimensions with daily scheduling
- **Column and Row-Level Security** - Masking policies for PII and row access policies for store, consent, and staff
  data
- **UK-Specific Features** - Fiscal year (April 6 to April 5), VAT calculations, bank holidays, and postcode validation

______________________________________________________________________

## Architecture

```mermaid
graph TD
    subgraph "01_STAGING (Landing Zone)"
        STG[STG_* Tables<br/>Raw 1:1 Source] --> STRM[STRM_* Streams<br/>CDC Capture]
    end

    subgraph "02_ODS (Operational Data Store)"
        STRM --> VW[VW_ODS_* Views<br/>Deduplication]
        VW --> PRC[PRC_MERGE_* Procedures<br/>Merge Logic]
        PRC --> ODS[ODS_* Tables<br/>Audited Records]
        TSK[TSK_* Tasks<br/>Scheduled] --> PRC
    end

    subgraph "03_DOMAIN (Analytics)"
        ODS --> LOAD_DIM[PRC_LOAD_DIM_*<br/>SCD Type 1/2]
        LOAD_DIM --> DIM[DIM_* Tables<br/>8 Dimensions]
        ODS --> LOAD_FCT[PRC_LOAD_FCT_*<br/>Point-in-Time]
        DIM --> LOAD_FCT
        LOAD_FCT --> FCT[FCT_* Tables<br/>4 Facts]
        DIM --> VIEWS[VW_* Views<br/>BI Layer]
        FCT --> VIEWS
    end

    subgraph "04_UTILS (Orchestration)"
        MASTER[PRC_LOAD_ALL_LAYERS<br/>Master Orchestration]
        MASTER --> ODS
        MASTER --> DIM
        MASTER --> FCT
    end

    subgraph "05_GOVERNANCE (Quality & Security)"
        DQ[Data Quality<br/>25+ Rules]
        MSK[Masking Policies<br/>PII Protection]
        RLS[Row-Level Security<br/>Store/Customer Filter]
        FCT -.->|Validated by| DQ
        DIM -.->|Protected by| MSK
        FCT -.->|Filtered by| RLS
    end

    style MASTER fill:#ff6b6b
    style VIEWS fill:#4ecdc4
    style DQ fill:#ffe66d
```

### Layer Overview

| Layer             | Purpose                            | Key Objects                                 |
| ----------------- | ---------------------------------- | ------------------------------------------- |
| **01_STAGING**    | Raw data landing (1:1 with source) | 10 STG\_\* tables, 10 CDC streams           |
| **02_ODS**        | Deduplicated operational store     | 10 ODS\_\* tables, views, procedures, tasks |
| **03_DOMAIN**     | Dimensional model for analytics    | 8 DIM\_*, 4 FCT\_*, 5 VW\_\*                |
| **04_UTILS**      | Utilities and orchestration        | Event logging, master load procedure        |
| **05_GOVERNANCE** | Security and quality               | Masking policies, row access, DQ framework  |

______________________________________________________________________

## Dimensional Model

### Dimensions

| Table                 | SCD Type | Tracked Changes                           |
| --------------------- | -------- | ----------------------------------------- |
| DIM_DATE              | Type 0   | Static UK calendar (2024-2028)            |
| DIM_CUSTOMER          | Type 2   | Address changes, loyalty tier progression |
| DIM_PRODUCT           | Type 2   | Price and category changes                |
| DIM_STAFF             | Type 2   | Promotions, pay rises, store transfers    |
| DIM_STORE             | Type 1   | Current state only                        |
| DIM_GEOGRAPHY         | Type 0   | Static UK regions and postcodes           |
| DIM_PAYMENT_METHOD    | Type 0   | Payment types                             |
| DIM_TRANSACTION_FLAGS | Type 0   | Online, gift, and discount flags          |

### Fact Tables

| Table                  | Grain             | Key Measures                                   |
| ---------------------- | ----------------- | ---------------------------------------------- |
| FCT_SALES              | Line item         | Revenue, VAT, discount, gross profit, margin % |
| FCT_LOYALTY            | Points event      | Points earned, redeemed, and balance           |
| FCT_TIMESHEET          | Shift             | Hours worked, regular and overtime pay         |
| FCT_INVENTORY_SNAPSHOT | Product/store/day | Stock levels and reorder flags                 |

______________________________________________________________________

## ETL Pipeline

The master orchestration procedure `PRC_LOAD_ALL_LAYERS` runs a 4-phase sequential pipeline:

1. **Phase 1 - ODS Layer**: Deduplicate and load from Staging via CDC streams
2. **Phase 2 - Dimensions**: Apply SCD Type 1/2 logic to all dimension tables
3. **Phase 3 - Facts**: Load fact tables with point-in-time dimension joins
4. **Phase 4 - Data Quality**: Execute 25+ validation rules and update dashboards

Each phase handles errors independently so a failure in one layer does not block others.

**Point-in-time join example**:

```sql
-- Get product cost at time of sale, not the current cost
JOIN DIM_PRODUCT p
  ON f.PRODUCT_ID = p.PRODUCT_ID
 AND f.TRANSACTION_TIMESTAMP >= p.EFFECTIVE_FROM
 AND (f.TRANSACTION_TIMESTAMP < p.EFFECTIVE_TO OR p.EFFECTIVE_TO IS NULL)
```

______________________________________________________________________

## Business Intelligence Layer

| View                   | Purpose                                                         |
| ---------------------- | --------------------------------------------------------------- |
| VW_SALES_ANALYSIS      | Revenue, profit, and margin across all dimensions               |
| VW_CUSTOMER_360        | RFM scoring, lifecycle stage, and customer lifetime value       |
| VW_STORE_PERFORMANCE   | Revenue per staff, revenue per sq ft, regional ranking          |
| VW_PRODUCT_PERFORMANCE | Velocity classification, margins, and dead stock identification |
| VW_LOYALTY_SUMMARY     | Points liability, redemption rate, and breakage analysis        |

______________________________________________________________________

## Data Governance

**Column-level security** (masking policies):

| Policy            | Applies To               | Analyst View                      |
| ----------------- | ------------------------ | --------------------------------- |
| MSK_EMAIL         | Customer and staff email | Domain only (`***@example.com`)   |
| MSK_PHONE         | Phone numbers            | Last 3 digits (`+44 **** ***123`) |
| MSK_CUSTOMER_NAME | Customer names           | Initials only (`J. S.`)           |
| MSK_POSTCODE      | UK postcodes             | Outward code only (`SW1A ***`)    |

**Row-level security** (row access policies):

- `RAP_STORE_ACCESS` - Store managers see only their stores
- `RAP_CUSTOMER_CONSENT` - Marketing sees only GDPR-consented customers
- `RAP_STAFF_ACCESS` - Staff see own data; managers see reports

**Data quality**: 25+ daily validation rules across completeness, accuracy, validity, uniqueness, consistency, and
timeliness dimensions. Results published to `VW_DQ_DASHBOARD` and `VW_DQ_ALERTS`.

______________________________________________________________________

## Project Structure

```text
techtrend-database/
├── README.md
├── Brief/                          # Business context and requirements
├── Schema/
│   └── Schema.dbml                 # Entity-relationship schema (dbdiagram.io)
├── Snowflake/
│   ├── 00_INIT/
│   │   └── CREATE_ENV.sql          # Database and schema setup
│   ├── 01_STAGING/
│   │   ├── Tables/                 # 10 STG_* landing tables
│   │   └── Streams/                # 10 CDC streams
│   ├── 02_ODS/
│   │   ├── Tables/                 # 10 ODS_* tables
│   │   ├── Views/                  # 10 deduplication views
│   │   ├── Procedures/             # 10 merge procedures
│   │   └── Tasks/                  # 10 scheduled tasks
│   ├── 03_DOMAIN/
│   │   ├── Tables/                 # 8 dimension and 4 fact tables
│   │   ├── Procedures/             # SCD and fact load procedures
│   │   └── Views/                  # 5 BI analytical views
│   ├── 04_UTILS/
│   │   └── Procedures/             # Logging utility and master orchestration
│   └── 05_GOVERNANCE/
│       ├── 00_ROLES_AND_ACCESS.sql
│       ├── 01_MASKING_POLICIES.sql
│       ├── 02_ROW_ACCESS_POLICIES.sql
│       └── 03_DATA_QUALITY.sql
└── Test_Data/
    ├── STG_*.csv                   # Sample CSV files for each staging table
    └── LOAD_TEST_DATA.sql
```

______________________________________________________________________

## Deployment

### Prerequisites

- Snowflake account with `ACCOUNTADMIN` role
- Warehouse named `COMPUTE_WH` (or update scripts accordingly)

### Sequential Deployment

```sql
-- 1. Initialise environment
@00_INIT/CREATE_ENV.sql

-- 2. Deploy utilities
@04_UTILS/Procedures/UTL_LOG_EVENT.sql
@04_UTILS/Procedures/PRC_LOAD_ALL_LAYERS.sql

-- 3. Staging layer
@01_STAGING/Tables/*.sql
@01_STAGING/Streams/*.sql

-- 4. ODS layer
@02_ODS/Tables/*.sql
@02_ODS/Views/*.sql
@02_ODS/Procedures/*.sql
@02_ODS/Tasks/*.sql

-- 5. Domain layer
@03_DOMAIN/Tables/*.sql
@03_DOMAIN/Procedures/*.sql
@03_DOMAIN/Views/*.sql

-- 6. Governance (optional)
@05_GOVERNANCE/00_ROLES_AND_ACCESS.sql
@05_GOVERNANCE/01_MASKING_POLICIES.sql
@05_GOVERNANCE/02_ROW_ACCESS_POLICIES.sql
@05_GOVERNANCE/03_DATA_QUALITY.sql

-- 7. Load test data
@Test_Data/LOAD_TEST_DATA.sql

-- 8. Run full pipeline
CALL TECHTREND_DB.UTILS.PRC_LOAD_ALL_LAYERS(TRUE, NULL);
```

### Daily Operations

```sql
-- Enable the scheduled daily pipeline (runs at 2 AM UTC)
ALTER TASK TECHTREND_DB.UTILS.TSK_DAILY_PIPELINE_RUN RESUME;

-- Monitor task history
SELECT * FROM TABLE(INFORMATION_SCHEMA.TASK_HISTORY())
WHERE NAME = 'TSK_DAILY_PIPELINE_RUN'
ORDER BY SCHEDULED_TIME DESC;
```

______________________________________________________________________

## Re-running the scripts

Table scripts use `CREATE TABLE IF NOT EXISTS`, so running them again never drops or empties a table that already holds
data. The trade-off is that they do not change an existing table: to alter a column, write an explicit `ALTER TABLE` and
update the script to match, or drop the table on purpose in a development account.

## Tech Stack

- **Platform**: Snowflake Cloud Data Platform
- **Language**: SQL (Snowflake dialect)
- **Methodology**: Kimball dimensional modelling, medallion architecture
- **Security**: Column-level masking, row-level access policies, GDPR-aligned consent tracking

______________________________________________________________________

## Author

**Elliott Fairhall**

- **GitHub**: [@ElliottFairhall](https://github.com/ElliottFairhall)
- **Website**: [data-flakes.dev](https://data-flakes.dev)
- **LinkedIn**: [Elliott Fairhall](https://uk.linkedin.com/in/elliott-fairhall-666945105)
