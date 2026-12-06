DECLARE @database_name SYSNAME = DB_NAME();

IF NOT EXISTS (
    SELECT 1
    FROM sys.databases
    WHERE name = @database_name
      AND is_cdc_enabled = 1
)
BEGIN
    EXEC msdb.dbo.gcloudsql_cdc_enable_db @database_name;
END;
GO

DECLARE @table_name SYSNAME;
DECLARE table_cursor CURSOR LOCAL FAST_FORWARD FOR
    SELECT t.name
    FROM sys.tables AS t
    INNER JOIN sys.schemas AS s ON s.schema_id = t.schema_id
    WHERE s.name = N'dbo'
      AND t.is_ms_shipped = 0
      AND t.is_tracked_by_cdc = 0;

OPEN table_cursor;
FETCH NEXT FROM table_cursor INTO @table_name;

WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC sys.sp_cdc_enable_table
        @source_schema = N'dbo',
        @source_name = @table_name,
        @role_name = NULL,
        @supports_net_changes = 0;

    FETCH NEXT FROM table_cursor INTO @table_name;
END;

CLOSE table_cursor;
DEALLOCATE table_cursor;
GO

EXEC sys.sp_cdc_change_job @job_type = N'capture', @pollinginterval = 86399;

DECLARE @capture_job_id UNIQUEIDENTIFIER;
DECLARE @agent_session_id INT = (SELECT MAX(session_id) FROM msdb.dbo.syssessions);
DECLARE @stop_attempt INT = 0;

SELECT @capture_job_id = job_id
FROM msdb.dbo.sysjobs
WHERE name = CONCAT(N'cdc.', DB_NAME(), N'_capture');

IF @capture_job_id IS NULL
    THROW 50000, 'The SQL Server CDC capture job was not found.', 1;

IF EXISTS (
    SELECT 1
    FROM msdb.dbo.sysjobactivity
    WHERE session_id = @agent_session_id
      AND job_id = @capture_job_id
      AND start_execution_date IS NOT NULL
      AND stop_execution_date IS NULL
)
BEGIN
    EXEC sys.sp_cdc_stop_job @job_type = N'capture';
END;

WHILE @stop_attempt < 30
  AND EXISTS (
      SELECT 1
      FROM msdb.dbo.sysjobactivity
      WHERE session_id = @agent_session_id
        AND job_id = @capture_job_id
        AND start_execution_date IS NOT NULL
        AND stop_execution_date IS NULL
  )
BEGIN
    WAITFOR DELAY '00:00:01';
    SET @stop_attempt += 1;
END;

IF EXISTS (
    SELECT 1
    FROM msdb.dbo.sysjobactivity
    WHERE session_id = @agent_session_id
      AND job_id = @capture_job_id
      AND start_execution_date IS NOT NULL
      AND stop_execution_date IS NULL
)
    THROW 50000, 'The SQL Server CDC capture job did not stop in time.', 1;

IF NOT EXISTS (
    SELECT 1
    FROM msdb.dbo.sysjobactivity
    WHERE session_id = @agent_session_id
      AND job_id = @capture_job_id
      AND start_execution_date IS NOT NULL
      AND stop_execution_date IS NULL
)
BEGIN
    EXEC sys.sp_cdc_start_job @job_type = N'capture';
END;
GO

ALTER DATABASE AdventureWorksDW2017 SET ALLOW_SNAPSHOT_ISOLATION ON;
GO
