DECLARE @snapshot_database SYSNAME = QUOTENAME(DB_NAME());
DECLARE @snapshot_sql NVARCHAR(MAX) =
    N'ALTER DATABASE ' + @snapshot_database + N' SET ALLOW_SNAPSHOT_ISOLATION ON;';
EXEC sys.sp_executesql @snapshot_sql;
GO
