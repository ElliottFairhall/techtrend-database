# TechTrend Database - Architecture and design rationale

*Last updated: 2026-11-07 · commit 2edefc322*

## 1. Purpose and scope

A Snowflake data platform design for a fictional UK technology retailer with 30 stores. It covers products, customers,
stores, staff, purchases, timesheets, loyalty points and customer communications. The project has two parts: a
first-stage transactional design in the `Stored Procedures/` folder (PostgreSQL-style tables, procedures and views), and
a later warehouse in `Snowflake/` that models the same entities as staging, ODS and a Kimball star schema. It is the
first and most complete of three warehouse projects in this portfolio; `securelife-database` names it as its "Style
Reference".

It is a learning and portfolio project, not a production system. Nothing has been run against production data and the
SQL was not executed when this document was written. The README badge says "Production-Ready", which the evidence in
section 8 does not support. Deployment steps are in the [README](../README.md); the scenario is in `Brief/Client Brief`.

## 2. How this project was built

This project was built with Claude Code (Anthropic's AI coding assistant) in a complementary role. Elliott Fairhall is
the author and owner: the project is debugged, tested and used by him for learning and development, and the design
decisions below are explained so that they can be understood, questioned and learned from. AI assistance does not
replace that work, and nothing in this repository should be read as an unreviewed, machine-only product. The gaps listed
in section 8 are the result of the SQL not having been run end to end.

## 3. Architecture at a glance

```mermaid
graph LR
    CSV["Test_Data CSV and LOAD_TEST_DATA.sql - (synthetic, internal stage)"]
    STG["STAGING.STG_* (10 tables) - (Snowflake tables + 10 streams)"]
    VW["ODS.VW_ODS_* - (SQL views, dedupe)"]
    TSK["ODS.TSK_MERGE_ODS_* - (Snowflake tasks, hourly CRON)"]
    PRC["ODS.PRC_MERGE_ODS_* - (Scripting MERGE, MD5)"]
    ODS["ODS.ODS_* (10 tables) - (Snowflake tables)"]
    LDD["DOMAIN.PRC_LOAD_DIM_* - (Scripting, SCD1/SCD2)"]
    DIM["DOMAIN.DIM_* (8) - (Snowflake tables)"]
    LDF["DOMAIN.PRC_LOAD_FCT_* - (Scripting, point-in-time joins)"]
    FCT["DOMAIN.FCT_* (4) - (Snowflake tables)"]
    DYN["DOMAIN.DYN_* - (Dynamic tables, 5 min lag)"]
    BI["DOMAIN.VW_* (5) - (BI SQL views)"]
    ORCH["UTILS.PRC_LOAD_ALL_LAYERS - (Scripting orchestrator)"]
    GOV["GOVERNANCE - (masking, row access, DQ rules)"]

    CSV -->|"is loaded into"| STG
    STG -->|"exposes new rows to"| VW
    TSK -->|"calls when stream has data"| PRC
    VW -->|"feeds"| PRC
    PRC -->|"merges into"| ODS
    ODS -->|"is read by"| LDD
    LDD -->|"writes"| DIM
    ODS -->|"is read by"| LDF
    DIM -->|"supplies keys to"| LDF
    LDF -->|"inserts into"| FCT
    FCT -->|"refreshes"| DYN
    FCT -->|"is read by"| BI
    DIM -->|"is read by"| BI
    ORCH -->|"calls"| LDD
    ORCH -->|"calls"| LDF
    GOV -->|"protects"| DIM
    GOV -->|"protects"| FCT
```

Raw rows land in staging, a stream and an hourly task feed idempotent merges into the ODS, and procedures load a star
schema from the ODS. Governance objects sit across the domain tables. The orchestrator is meant to run the dimension and
fact loads in order.

## 4. Components

| Layer                   | Schema          | Key objects                                                                | Folder                                       |
| ----------------------- | --------------- | -------------------------------------------------------------------------- | -------------------------------------------- |
| First-stage OLTP design | n/a             | PostgreSQL-style tables, 10 stored procedures, 4 views                     | `Stored Procedures/`                         |
| Environment             | `TECHTREND_DB`  | database and four schemas only (no warehouse; scripts assume `COMPUTE_WH`) | `Snowflake/00_INIT`                          |
| Staging                 | `STAGING`       | 10 `STG_*` tables, 10 streams                                              | `Snowflake/01_STAGING`                       |
| ODS                     | `ODS`           | 10 `ODS_*` tables, 10 views, 10 merge procedures, 10 tasks                 | `Snowflake/02_ODS`                           |
| Domain                  | `DOMAIN`        | 8 dimensions, 4 facts, 2 dynamic tables, 5 BI views, load procedures       | `Snowflake/03_DOMAIN`                        |
| Utilities               | `UTILS`         | `UTL_LOG_EVENT`, `PRC_LOAD_ALL_LAYERS`, event table, DQ tables             | `Snowflake/04_UTILS`, `01_SETUP_LOGGING.sql` |
| Governance              | `UTILS` objects | 10 roles, 8 masking policies, row access policies, DQ rules and task       | `Snowflake/05_GOVERNANCE`                    |

### Lineage summary

| Output                                                                                                         | Built from                                            | Grain                                  | History treatment                  |
| -------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------- | -------------------------------------- | ---------------------------------- |
| `ODS_*`                                                                                                        | one stream per staging table                          | one row per natural key                | hash-gated update, no history      |
| `DIM_CUSTOMER`, `DIM_PRODUCT`, `DIM_STAFF`                                                                     | matching `ODS_*`                                      | one row per version                    | SCD Type 2                         |
| `DIM_STORE`                                                                                                    | `ODS_STORE`                                           | one row per store                      | SCD Type 1                         |
| `DIM_DATE`, `DIM_GEOGRAPHY`, `DIM_PAYMENT_METHOD`, `DIM_TRANSACTION_FLAGS`                                     | generated or seeded                                   | one row per member                     | Type 0                             |
| `FCT_SALES`                                                                                                    | `ODS_PURCHASE` + `ODS_PURCHASE_ITEM` + six dimensions | one row per purchase line              | insert if absent                   |
| `FCT_LOYALTY`, `FCT_TIMESHEET`, `FCT_INVENTORY_SNAPSHOT`                                                       | loyalty, timesheet and product ODS tables             | points event, shift, product/store/day | append                             |
| `DYN_CATEGORY_TRENDS`, `DYN_STORE_PERFORMANCE_STATS`                                                           | `FCT_SALES` + dimensions                              | category/day, store aggregates         | dynamic table, 5 minute target lag |
| `VW_SALES_ANALYSIS`, `VW_CUSTOMER_360`, `VW_STORE_PERFORMANCE`, `VW_PRODUCT_PERFORMANCE`, `VW_LOYALTY_SUMMARY` | facts + dimensions                                    | per view                               | live views                         |

Column definitions are in the DDL files (each carries `COMMENT` clauses) and in
[Schema/Schema.dbml](../Schema/Schema.dbml); they are not repeated here.

Business rules worth knowing: `FCT_SALES` computes VAT at the UK standard rate of 20 per cent on net sales and gross
profit from the product dimension cost; the fiscal year in `DIM_DATE` follows the UK tax year; prices in `DIM_PRODUCT`
include VAT.

### Data quality and security rules (as implemented)

| Area         | What exists                                                                                                                                                                                                             | Effect on failure                                          |
| ------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------- |
| Data quality | `DQ_RULES` table seeded with about 20 rules across six dimensions (README says 25+); `PRC_RUN_DATA_QUALITY`; `VW_DQ_DASHBOARD` and `VW_DQ_ALERTS`; daily task `TSK_DAILY_DQ_CHECK` (06:00 UTC, created but not resumed) | results logged to `DQ_VALIDATION_LOG`; load is not blocked |
| Masking      | policies for email, phone, name, street, postcode, card number, NI number and a tokenise function, applied to ODS and dimension customer and staff columns                                                              | role-dependent partial or full masking                     |
| Row access   | `RAP_STORE_ACCESS`, `RAP_CUSTOMER_CONSENT`, `RAP_TEMPORAL_ACCESS`, `RAP_STAFF_ACCESS` with mapping tables in `UTILS`                                                                                                    | rows filtered by role and mapping                          |
| Roles        | admin, steward, analyst, store manager, customer service, marketing, HR, payroll, ETL, staff, with a small hierarchy                                                                                                    | grants per schema or table                                 |

## 5. Data and control flow

1. Synthetic CSV files (10 files, 10 to 22 rows each) are uploaded to an internal stage and copied into staging by
   `Test_Data/LOAD_TEST_DATA.sql`.
2. Each staging table has a stream. The `VW_ODS_*` view keeps the latest row per key using `QUALIFY ROW_NUMBER()`.
3. Each ODS merge procedure computes `MD5` over an `ARRAY_CONSTRUCT` of the tracked columns and merges: insert when new,
   update when the hash differs. Each procedure logs start and completion through `UTL_LOG_EVENT`. An hourly task per
   entity runs the merge when its stream has data (tasks are created suspended and must be resumed).
4. Dimension procedures expire changed current rows (`EFFECTIVE_TO`, `IS_CURRENT = FALSE`) and insert new versions, then
   insert brand new keys. Fact procedures resolve surrogate keys with point-in-time joins and compute measures.
5. Dynamic tables recompute category and store aggregates within five minutes of a fact change.
6. `PRC_LOAD_ALL_LAYERS(run_dq, load_date)` wraps each step in its own exception block and records a text execution log.

State lives in Snowflake: stream offsets, table contents and the log tables. A failing step is counted and execution
continues, except that facts are skipped if any dimension failed.

## 6. Design rationale

### Two stages: relational design first, warehouse second

- **Why:** the brief (`Brief/Client Brief`) asks for a SQL database covering products, customers, sales and inventory,
  with stores and loyalty. The `Stored Procedures/` folder holds that first deliverable (tables with `SERIAL` keys,
  `plpgsql` procedures such as `ProcessPurchaseStoredProc`, and views). The Snowflake warehouse reuses the same
  entities, which is why staging column names (`NAME`, `COST_PRICE`, `WARRANTY_PERIOD`) match the first-stage tables.
- **Gave up:** two SQL dialects and two sets of definitions that can drift apart; the OLTP folder is not wired to
  Snowflake.
- **Alternative not taken:** a single Snowflake design from the start, or generated staging DDL from the OLTP schema.
- **Evidence:** inferred from file contents and dialects. The git history for the `Stored Procedures` folder shows only
  the move to the public repository (`ba0ca05eb`), so the order of work is not recorded.

### Medallion layers: staging, ODS, domain

- **Why:** the schema file (`Schema/Schema.dbml`) states the layers: staging as "raw data landing (CDC-enabled)", ODS as
  "deduplicated, audit-tracked", domain as star schema. A 1:1 staging area isolates source mess; the ODS holds the clean
  current state; the domain layer is shaped for analysis.
- **Gave up:** every entity needs a table, stream, view, procedure and task, which is a lot of scaffolding for ten small
  tables.
- **Alternative not taken:** dbt models over staging, which would cut the boilerplate; not used because the aim was to
  practise native Snowflake objects (streams, tasks, dynamic tables).
- **Evidence:** documented (`Schema.dbml`, README). The dbt comparison is the author's reading and is listed in section
  10\.

### Streams, hourly tasks and a hash-gated merge for the ODS

- **Why:** a stream gives change capture without timestamps in the source, a task with `SYSTEM$STREAM_HAS_DATA` avoids
  running when there is nothing to do, and an `MD5` over `ARRAY_CONSTRUCT` makes a merge idempotent and avoids needless
  updates. `ARRAY_CONSTRUCT` prevents the false matches that plain string concatenation can produce.
- **Gave up:** the customer hash includes `CREATED_ON` and `CUSTOMER_ID`, so it is a near-full-row hash (good), but the
  procedure only reads stream rows with `METADATA$ACTION = 'INSERT'`, so deletes in staging are never reflected. One
  task per entity means no cross-entity ordering, so a purchase item can arrive before its product.
- **Alternative not taken:** one task graph with dependencies, or `COPY INTO` plus `MERGE` driven from a single load
  procedure.
- **Evidence:** documented in the DQ and README text ("CDC Capture", "Idempotent"); trade-offs inferred.

### Dimensional model: star schema with conformed, junk and degenerate dimensions

- **Why:** `Schema.dbml` lists the modelling patterns the project sets out to demonstrate: star schema, SCD 1 and 2,
  role-playing date dimension, conformed dimensions, junk dimension (`DIM_TRANSACTION_FLAGS`), degenerate dimensions
  (purchase, item and receipt ids in `FCT_SALES`), bridge tables and "Data Vault 2.0 concepts in ODS (hash keys, audit
  columns)". Grain for sales is one row per purchase line item, the lowest useful grain for product and basket analysis.
- **Gave up:** eight dimensions and four facts for a small dataset adds overhead; the "bridge tables" and Data Vault
  concepts in the schema file are only partly present in the SQL (hash and audit columns yes, bridge DDL not found).
- **Alternative not taken:** a wide denormalised sales table, simpler for BI but it loses point-in-time history.
- **Evidence:** documented (`Schema.dbml` header, `FCT_SALES` column comments).

### SCD Type 2 for customer, product and staff; Type 1 for store; static dimensions as Type 0

- **Why:** each choice is stated in the procedure headers. Product price, cost, category and warranty changes are
  tracked so historical margin is right; staff position, pay rate, manager and store changes are tracked for HR and
  payroll history; non-analytical attributes are overwritten; the store dimension keeps current state only.
- **Gave up:** `EFFECTIVE_FROM` is the load time rather than the business effective date, so a first load of historical
  sales (the README's point-in-time join) can fail to find a matching version. The product dimension procedure also
  refers to columns that the ODS table does not have: it selects `PRODUCT_NAME`, `SKU`, `SUBCATEGORY`, `BRAND`, `COST`
  and `WARRANTY_MONTHS`, while `ODS_PRODUCT` has `NAME`, `COST_PRICE` and `WARRANTY_PERIOD`. As written it would not
  run.
- **Alternative not taken:** `MERGE`-based SCD2 with business-dated effective ranges and a seeded earliest version.
- **Evidence:** documented in procedure header comments; defects inferred from comparing DDL.

### Facts reference dimensions by surrogate key, with calculated measures stored

- **Why:** storing gross, discount, VAT, total, cost, profit and margin in `FCT_SALES` makes BI queries simple and keeps
  business rules in one place. Surrogate keys let history be joined at the time of the sale.
- **Gave up:** stored measures cannot be re-derived if the rule changes without a reload. VAT is a fixed 20 per cent in
  the procedure, not per product. There is also a second, older sales loader, `PRC_LOAD_DOMAIN_SALES`, with only six
  columns and no point-in-time logic.
- **Alternative not taken:** compute measures in the BI views.
- **Evidence:** documented in the procedure header.

### Dynamic tables for aggregates instead of tasks and procedures

- **Why:** `DYN_CATEGORY_TRENDS` and `DYN_STORE_PERFORMANCE_STATS` define the result as a query with
  `TARGET_LAG = '5 minutes'`, so Snowflake handles refresh. This suits simple group-by aggregates and shows a modern
  alternative to task chains.
- **Gave up:** continuous refresh uses the warehouse credits whenever `FCT_SALES` changes, which is not sensible for a
  demonstration that loads data once.
- **Alternative not taken:** the BI views only (no storage and no refresh cost) or a scheduled procedure.
- **Evidence:** inferred from the DDL.

### Security: role set, column masking and row access policies

- **Why:** the brief requires "industry standards for data security". A role per job function (analyst, store manager,
  marketing, HR, payroll, ETL) with masking by role and row filters by store, consent and staff identity is a realistic
  retail pattern. Mapping tables in `UTILS` hold who may see which store.
- **Gave up:** policy logic keys on `CURRENT_ROLE()` names, so a new role must be edited into every policy. The masking
  policies are also applied to the ODS customer table, and the ETL role is not in the allowed-role lists for name or
  email. A dimension load that reads masked ODS columns as the ETL role would copy masked values into `DIM_CUSTOMER`.
  `TODO: verify` on a live account. Grants use `ALL TABLES` at execution time with no future grants.
- **Alternative not taken:** tag-based masking so a classification tag drives policy, plus future grants.
- **Evidence:** documented intent (policy comments, README); the ETL interaction is inferred.

### Orchestration: one master procedure with per-step error handling

- **Why:** a master procedure documents the load order and counts successes and errors by phase; skipping facts when a
  dimension failed prevents orphan fact rows.
- **Gave up:** the file notes "For brevity" and calls only `PRC_MERGE_ODS_CUSTOMER` in the ODS phase, so nine ODS merges
  rely on their own hourly tasks. Procedure-level `EXCEPTION` blocks return an error string instead of raising, so the
  caller may see "success" when a step failed. The daily pipeline task named in the README is commented out in the file.
- **Alternative not taken:** a Snowflake task graph with explicit dependencies and failure alerts.
- **Evidence:** documented (comments in `PRC_LOAD_ALL_LAYERS.sql`); consequences inferred.

### Test data: small synthetic CSVs loaded through a stage

- **Why:** 10 to 22 rows per entity with `+44 7700 900xxx` style phone numbers, `email.com` addresses and made-up names
  are enough to follow a purchase through every layer and are safe to publish. A CSV file format and internal stage make
  the load repeatable.
- **Gave up:** no volume, no negative cases and no expected-result assertions. At least one product name contains an
  unbalanced double quote (`Apple MacBook Pro 14"`), which can break CSV loads that use quote-enclosed fields.
- **Alternative not taken:** `INSERT` seed scripts (used in `securelife-database`) or generated data at scale.
- **Evidence:** documented (`LOAD_TEST_DATA.sql` header); quote issue inferred from the CSV.

### Safe re-runs, naming and folder numbering

- **Why:** commit `0ff5dc30d` ("stop re-runs wiping data, use CREATE TABLE IF NOT EXISTS") replaced
  `CREATE OR REPLACE TABLE` after re-runs emptied tables; it records that the change was not run against Snowflake.
  Numbered folders (`00_INIT` to `05_GOVERNANCE`) give deployment order, prefixes (`STG_`, `ODS_`, `DIM_`, `FCT_`,
  `DYN_`, `VW_`, `PRC_`, `TSK_`, `STRM_`) show an object's layer or kind, and fully qualified names make each script
  independent of session context.
- **Gave up:** scripts no longer change existing tables; and numbering is not perfectly consistent
  (`01_SETUP_LOGGING.sql` and `02_UTL_LOG_EVENT.sql` sit directly under `Snowflake/`, while `UTL_LOG_EVENT.sql` is also
  under `04_UTILS`).
- **Alternative not taken:** versioned migration tooling.
- **Evidence:** documented (that commit, README); inconsistencies inferred.

## 7. Quality and testing

No automated tests exist. Quality controls are the declarative DQ rules in `UTILS.DQ_RULES`, the `UTL_LOG_EVENT` log and
the manual CSV load. SQLFluff and pre-commit settings are at repository level. A failure shows as an error row in the
log, a count in `DQ_VALIDATION_LOG`, a task history entry, or a procedure returning an `ERROR:` string. Nothing was run
for this document. At least one DQ rule appears to reference a column name (`PRODUCT_SKU`) that differs from the
dimension (`SKU`); `TODO: verify`.

## 8. Constraints, limitations and known gaps

- `PRC_LOAD_DIM_PRODUCT` column names do not match `ODS_PRODUCT` (section 6); the same style of mismatch may exist in
  other loaders. `TODO: verify` by deploying to a development account.
- `PRC_LOAD_ALL_LAYERS` invokes only one ODS merge and its daily task is commented out; the README describes a
  four-phase pipeline with a scheduled run that is not deployed by the scripts.
- The README prerequisite now asks for a role that can create a database and warehouse (`SYSADMIN` is enough) instead of
  `ACCOUNTADMIN`. `ACCOUNTADMIN` is only mentioned for the optional account-level event table, which is commented out.
- `00_INIT/CREATE_ENV.sql` creates no warehouse, role or grants; tasks and dynamic tables assume `COMPUTE_WH`.
- Tasks are created suspended by default and need `ALTER TASK ... RESUME`.
- Merges ignore delete events; the ODS holds no history; SCD2 effective dates are load times.
- Masking applied to ODS customer columns may affect the ETL role (section 6).
- Duplicate sales loader (`PRC_LOAD_DOMAIN_SALES`) and duplicate logging helper locations.
- The README previously claimed "25+ rules", "Production-Ready" and "comprehensive error handling". It now says 20
  seeded rules, marks the project as a learning project with no tests, and notes that only one ODS merge is wired into
  `PRC_LOAD_ALL_LAYERS`. The "8 dimensions and 4 facts with a 6-dimension star" wording is unchanged and `TODO: verify`.
- `Stored Procedures/` is PostgreSQL syntax (for example `SERIAL`, `plpgsql`, `NOW()`) and will not run on Snowflake.
- `CREATE OR REPLACE` is still used for procedures, views, masking policies, tasks, dynamic tables, the file format and
  the stage. Those objects hold no business rows, but `CREATE OR REPLACE STAGE` removes any files staged in it, and
  replacing a masking or row access policy that is attached to a table fails until it is detached. No
  `CREATE OR REPLACE TABLE` or `DATABASE` remains in `Snowflake/` (the environment script uses `IF NOT EXISTS`).

## 9. Running and extending

Follow the [README](../README.md); resume tasks deliberately and create a warehouse first. To add an entity: staging
table and stream, ODS table, view, merge procedure and task, dimension or fact loader, then a call in
`PRC_LOAD_ALL_LAYERS`, an entry in `DQ_RULES` and, if personal data, a masking policy. Update `Schema.dbml` in the same
change. Use `ALTER TABLE` for column changes, and keep ODS and domain column names aligned (see the product mismatch).

## 10. Rationale (confirmed by the owner)

Confirmed by Elliott Fairhall on 2026-11-07. This reasoning was first reconstructed from the code and commit history;
the owner has since agreed it is correct, so it is now the stated rationale rather than an inference.

- The OLTP-style `Stored Procedures/` folder is the original brief deliverable and the Snowflake warehouse was added
  later to demonstrate modern warehouse patterns on the same entities (reconstructed from file contents; no commit
  records order).
- Native Snowflake objects (streams, tasks, dynamic tables) were chosen over dbt to practise the platform's own
  features.
- Fixed 20 per cent VAT and load-time `EFFECTIVE_FROM` are simplifications for a demonstration data set.
- The governance layer was designed broadly (ten roles, eight masking policies) to show a realistic retail model rather
  than to protect real data, and it has not been exercised under each role.
- The "for brevity" ODS phase in the orchestrator means each ODS merge was meant to run through its own task, with the
  master procedure covering domain loads.
- "Production-Ready" in the README described a design target rather than a tested state. The README has been corrected.
