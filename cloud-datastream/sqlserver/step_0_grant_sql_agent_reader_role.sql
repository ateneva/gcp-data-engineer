USE msdb;
GO

DECLARE @member_name SYSNAME = USER_NAME();

IF @member_name = N'guest'
    THROW 50000, 'The SQL login is not mapped to a database user in msdb.', 1;

IF @member_name <> N'dbo'
   AND ISNULL(IS_ROLEMEMBER(N'SQLAgentReaderRole'), 0) <> 1
BEGIN
    DECLARE @statement NVARCHAR(MAX) =
        N'ALTER ROLE [SQLAgentReaderRole] ADD MEMBER ' + QUOTENAME(@member_name) + N';';
    EXEC sys.sp_executesql @statement;
END;
GO
