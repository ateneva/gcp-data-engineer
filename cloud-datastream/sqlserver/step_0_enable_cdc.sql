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

DECLARE @restart_attempt INT = 0;
DECLARE @capture_job_started BIT = 0;

WHILE @restart_attempt < 30 AND @capture_job_started = 0
BEGIN
    BEGIN TRY
        EXEC sys.sp_cdc_stop_job @job_type = N'capture';
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 22022
           OR ERROR_MESSAGE() NOT LIKE N'%not currently running%'
            THROW;
    END CATCH;

    WAITFOR DELAY '00:00:02';

    BEGIN TRY
        EXEC sys.sp_cdc_start_job @job_type = N'capture';
        SET @capture_job_started = 1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 22022
           OR ERROR_MESSAGE() NOT LIKE N'%already running%'
            THROW;

        SET @restart_attempt += 1;
    END CATCH;
END;

IF @capture_job_started = 0
    THROW 50000, 'Unable to restart the SQL Server CDC capture job.', 1;
GO

DECLARE @snapshot_database SYSNAME = QUOTENAME(DB_NAME());
DECLARE @snapshot_sql NVARCHAR(MAX) =
    N'ALTER DATABASE ' + @snapshot_database + N' SET ALLOW_SNAPSHOT_ISOLATION ON;';
EXEC sys.sp_executesql @snapshot_sql;
GO
