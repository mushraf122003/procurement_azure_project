
/* =====================================================================
   Procurement Management System — Control / Metadata Framework

   Target: Azure SQL Database
   Schema: ctrl

   Source: Neon PostgreSQL
   Source Schema: public

   Creates:
   1. ctrl.table_config
   2. ctrl.watermark
   3. ctrl.audit_log

   Source Tables:
   1. suppliers
   2. departments
   3. purchase_orders
   4. po_lines
   5. invoices

   Load Strategy:
   FULL  : suppliers, departments
   MERGE : purchase_orders, po_lines, invoices
   ===================================================================== */


-- ================================================================
-- STEP 1: CREATE CONTROL SCHEMA
-- ================================================================

IF NOT EXISTS (
    SELECT 1
    FROM sys.schemas
    WHERE name = 'ctrl'
)
BEGIN
    EXEC('CREATE SCHEMA ctrl');
END
GO


-- ================================================================
-- STEP 2: CREATE ctrl.table_config
-- One configuration row per source table
-- ================================================================

IF OBJECT_ID('ctrl.table_config', 'U') IS NULL
BEGIN

    CREATE TABLE ctrl.table_config (

        table_id             INT IDENTITY(1,1) PRIMARY KEY,

        source_system        VARCHAR(50) NOT NULL,

        source_schema_name   VARCHAR(100) NULL,

        source_table_name    VARCHAR(200) NULL,

        source_file_format   VARCHAR(20) NULL,

        source_path          VARCHAR(500) NULL,

        bronze_table_name    VARCHAR(200) NULL,

        silver_table_name    VARCHAR(200) NULL,

        gold_table_name      VARCHAR(200) NULL,

        load_type            VARCHAR(20) NOT NULL
                             CHECK (
                                 load_type IN ('FULL','APPEND','MERGE')
                             ),

        watermark_column     VARCHAR(100) NULL,

        merge_keys           VARCHAR(200) NULL,

        stage                VARCHAR(20) NOT NULL
                             CHECK (
                                 stage IN (
                                     'SOURCE_TO_SILVER',
                                     'SILVER_TO_GOLD'
                                 )
                             ),

        is_active            BIT NOT NULL DEFAULT 1,

        created_timestamp    DATETIME2 NOT NULL
                             DEFAULT SYSUTCDATETIME(),

        updated_timestamp    DATETIME2 NOT NULL
                             DEFAULT SYSUTCDATETIME()
    );

END
GO


-- ================================================================
-- STEP 3: CREATE ctrl.watermark
-- Stores the last successfully processed watermark per table
-- ================================================================

IF OBJECT_ID('ctrl.watermark', 'U') IS NULL
BEGIN

    CREATE TABLE ctrl.watermark (

        table_id               INT NOT NULL PRIMARY KEY,

        watermark_value        VARCHAR(200) NULL,

        last_updated_timestamp DATETIME2 NOT NULL
                               DEFAULT SYSUTCDATETIME(),

        CONSTRAINT FK_watermark_table_config
        FOREIGN KEY (table_id)
        REFERENCES ctrl.table_config(table_id)

    );

END
GO


-- ================================================================
-- STEP 4: CREATE ctrl.audit_log
-- Tracks pipeline execution for each table and stage
-- ================================================================

IF OBJECT_ID('ctrl.audit_log', 'U') IS NULL
BEGIN

    CREATE TABLE ctrl.audit_log (

        audit_id           INT IDENTITY(1,1) PRIMARY KEY,

        adf_run_id         VARCHAR(100) NOT NULL,

        table_id           INT NOT NULL,

        stage              VARCHAR(20) NOT NULL
                           CHECK (
                               stage IN (
                                   'SOURCE_TO_SILVER',
                                   'SILVER_TO_GOLD'
                               )
                           ),

        status             VARCHAR(20) NOT NULL
                           CHECK (
                               status IN (
                                   'SUCCESS',
                                   'FAILED',
                                   'IN_PROGRESS'
                               )
                           ),

        records_written    INT NULL,

        start_time         DATETIME2 NULL,

        end_time           DATETIME2 NULL,

        created_timestamp  DATETIME2 NOT NULL
                           DEFAULT SYSUTCDATETIME(),

        CONSTRAINT FK_audit_table_config
        FOREIGN KEY (table_id)
        REFERENCES ctrl.table_config(table_id)

    );

END
GO


-- ================================================================
-- STEP 5: SEED ctrl.table_config
-- Five procurement source tables from Neon PostgreSQL
-- ================================================================

INSERT INTO ctrl.table_config
(
    source_system,
    source_schema_name,
    source_table_name,
    source_file_format,
    source_path,
    bronze_table_name,
    silver_table_name,
    gold_table_name,
    load_type,
    watermark_column,
    merge_keys,
    stage,
    is_active
)

SELECT
    src.source_system,
    src.source_schema_name,
    src.source_table_name,
    src.source_file_format,
    src.source_path,
    src.bronze_table_name,
    src.silver_table_name,
    src.gold_table_name,
    src.load_type,
    src.watermark_column,
    src.merge_keys,
    src.stage,
    src.is_active

FROM
(
    VALUES

    -- ============================================================
    -- PROCUREMENT MASTER DATA (FULL LOAD)
    -- ============================================================

    (
        'neon_postgres',
        'public',
        'suppliers',
        NULL,
        NULL,
        'suppliers',
        'suppliers',
        NULL,
        'FULL',
        NULL,
        NULL,
        'SOURCE_TO_SILVER',
        1
    ),

    (
        'neon_postgres',
        'public',
        'departments',
        NULL,
        NULL,
        'departments',
        'departments',
        NULL,
        'FULL',
        NULL,
        NULL,
        'SOURCE_TO_SILVER',
        1
    ),

    -- ============================================================
    -- PROCUREMENT TRANSACTION DATA (INCREMENTAL MERGE)
    -- ============================================================

    (
        'neon_postgres',
        'public',
        'purchase_orders',
        NULL,
        NULL,
        'purchase_orders',
        'purchase_orders',
        NULL,
        'MERGE',
        'updated_at',
        'po_id',
        'SOURCE_TO_SILVER',
        1
    ),

    (
        'neon_postgres',
        'public',
        'po_lines',
        NULL,
        NULL,
        'po_lines',
        'po_lines',
        NULL,
        'MERGE',
        'updated_at',
        'po_line_id',
        'SOURCE_TO_SILVER',
        1
    ),

    (
        'neon_postgres',
        'public',
        'invoices',
        NULL,
        NULL,
        'invoices',
        'invoices',
        NULL,
        'MERGE',
        'updated_at',
        'invoice_id',
        'SOURCE_TO_SILVER',
        1
    )

) AS src
(
    source_system,
    source_schema_name,
    source_table_name,
    source_file_format,
    source_path,
    bronze_table_name,
    silver_table_name,
    gold_table_name,
    load_type,
    watermark_column,
    merge_keys,
    stage,
    is_active
)

WHERE NOT EXISTS
(
    SELECT 1
    FROM ctrl.table_config existing
    WHERE existing.source_system = src.source_system
      AND existing.source_schema_name = src.source_schema_name
      AND existing.source_table_name = src.source_table_name
      AND existing.stage = src.stage
);

GO


-- ================================================================
-- STEP 6: SEED ctrl.watermark
-- Initial watermark for incremental MERGE tables only
-- ================================================================

INSERT INTO ctrl.watermark
(
    table_id,
    watermark_value,
    last_updated_timestamp
)

SELECT
    table_id,
    '1900-01-01T00:00:00',
    SYSUTCDATETIME()

FROM ctrl.table_config

WHERE load_type IN ('APPEND', 'MERGE')

AND stage = 'SOURCE_TO_SILVER'

AND is_active = 1

AND NOT EXISTS
(
    SELECT 1
    FROM ctrl.watermark w
    WHERE w.table_id = ctrl.table_config.table_id
);

GO


-- ================================================================
-- STEP 7: VALIDATE METADATA CONFIGURATION
-- ================================================================

SELECT
    table_id,
    source_system,
    source_schema_name,
    source_table_name,
    bronze_table_name,
    silver_table_name,
    load_type,
    watermark_column,
    merge_keys,
    stage,
    is_active

FROM ctrl.table_config

ORDER BY table_id;

GO


-- ================================================================
-- STEP 8: VALIDATE WATERMARK CONFIGURATION
-- ================================================================

SELECT
    c.table_id,
    c.source_table_name,
    c.load_type,
    c.watermark_column,
    w.watermark_value,
    w.last_updated_timestamp

FROM ctrl.table_config c

LEFT JOIN ctrl.watermark w
    ON c.table_id = w.table_id

WHERE c.stage = 'SOURCE_TO_SILVER'

ORDER BY c.table_id;

GO


-- ================================================================
-- STEP 9: VALIDATE CONTROL TABLE RECORD COUNTS
-- ================================================================

SELECT
    'table_config' AS metadata_table,
    COUNT(*) AS total_records
FROM ctrl.table_config

UNION ALL

SELECT
    'watermark',
    COUNT(*)
FROM ctrl.watermark

UNION ALL

SELECT
    'audit_log',
    COUNT(*)
FROM ctrl.audit_log;

GO

-- Insert additional procurement partner feeds (ADLS CSV)

INSERT INTO ctrl.table_config
(
    source_system,
    source_schema_name,
    source_table_name,
    source_file_format,
    source_path,
    bronze_table_name,
    silver_table_name,
    gold_table_name,
    load_type,
    watermark_column,
    merge_keys,
    stage,
    is_active
)
VALUES

-- External supplier performance feed (APPEND)
(
    'adls_csv',
    NULL,
    'supplier_performance',
    'csv',
    'supplier_performance',
    'supplier_performance',
    'supplier_performance',
    NULL,
    'APPEND',
    'reported_at',
    NULL,
    'SOURCE_TO_SILVER',
    1
),

-- External payment terms feed (FULL)
(
    'adls_csv',
    NULL,
    'payment_terms',
    'csv',
    'payment_terms',
    'payment_terms',
    'payment_terms',
    NULL,
    'FULL',
    NULL,
    NULL,
    'SOURCE_TO_SILVER',
    1
);

-- Initialize watermark for APPEND table
INSERT INTO ctrl.watermark
(
    table_id,
    watermark_value,
    last_updated_timestamp
)
SELECT
    table_id,
    '1900-01-01T00:00:00',
    SYSUTCDATETIME()
FROM ctrl.table_config
WHERE source_table_name = 'supplier_performance'
  AND source_system = 'adls_csv'
  AND load_type = 'APPEND'
  AND stage = 'SOURCE_TO_SILVER'
  AND NOT EXISTS
  (
      SELECT 1
      FROM ctrl.watermark w
      WHERE w.table_id = ctrl.table_config.table_id
  );


  /* =====================================================================
   Seed data — ctrl.table_config (gold layer)
   3 analytics/reporting tables, each built by joining/aggregating multiple
   silver tables — no single source table, so source_table_name,
   bronze_table_name and silver_table_name are all NULL; the join/aggregation
   logic is hardcoded inside each gold notebook, not driven by this metadata.
   Full rebuild every run (load_type = FULL), no watermark/merge keys.
   ===================================================================== */

INSERT INTO ctrl.table_config
    (source_system, source_schema_name, source_table_name, source_file_format, source_path,
     bronze_table_name, silver_table_name, gold_table_name,
     load_type, watermark_column, merge_keys, stage, is_active)
VALUES
    ('silver', NULL, NULL, NULL, NULL,
     NULL, NULL, 'purchase_order_360',
     'FULL', NULL, NULL, 'SILVER_TO_GOLD', 1),

    ('silver', NULL, NULL, NULL, NULL,
     NULL, NULL, 'supplier_scorecard',
     'FULL', NULL, NULL, 'SILVER_TO_GOLD', 1),

    ('silver', NULL, NULL, NULL, NULL,
     NULL, NULL, 'department_monthly_spend',
     'FULL', NULL, NULL, 'SILVER_TO_GOLD', 1);
