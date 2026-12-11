
-- 1. Enable CDC on the database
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


--- 2. Enable CDC on all user tables in the dbo schema
USE [$(DatabaseName)];
GO

DECLARE @SchemaName SYSNAME = N'$(SchemaName)';
DECLARE @TableName  SYSNAME;

IF SCHEMA_ID(@SchemaName) IS NULL
BEGIN
    RAISERROR(N'Schema [%s] does not exist in database [%s].', 16, 1, @SchemaName, N'$(DatabaseName)');
    RETURN;
END;

DECLARE table_cursor CURSOR LOCAL FAST_FORWARD FOR
SELECT t.name
FROM sys.tables AS t
INNER JOIN sys.schemas AS s
    ON t.schema_id = s.schema_id
WHERE s.name = @SchemaName
  AND t.is_tracked_by_cdc = 0
  AND t.is_ms_shipped = 0;

OPEN table_cursor;
FETCH NEXT FROM table_cursor INTO @TableName;

WHILE @@FETCH_STATUS = 0
BEGIN
    BEGIN TRY
        EXEC sys.sp_cdc_enable_table
            @source_schema = @SchemaName,
            @source_name   = @TableName,
            @role_name     = NULL;
    END TRY
    BEGIN CATCH
        PRINT CONCAT(
            N'Skipped ', @SchemaName, N'.', @TableName, N': ',
            ERROR_MESSAGE()
        );
    END CATCH;

    FETCH NEXT FROM table_cursor INTO @TableName;
END;

CLOSE table_cursor;
DEALLOCATE table_cursor;
GO
