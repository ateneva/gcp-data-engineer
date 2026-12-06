CREATE OR ALTER PROCEDURE dbo.SetUpDatastreamJob
    @transaction_logs_retention_time INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @database_name SYSNAME = DB_NAME();
    DECLARE @job_name SYSNAME = CONCAT(@database_name, N'_DatastreamLogTruncationSafeguard');
    DECLARE @schedule_name SYSNAME = CONCAT(@database_name, N'_DatastreamRetentionSchedule');
    DECLARE @delayed_schedule_name SYSNAME = CONCAT(@database_name, N'_DatastreamDelayedRetentionSchedule');
    DECLARE @startup_schedule_name SYSNAME = CONCAT(@database_name, N'_DatastreamAgentStartup');
    DECLARE @command NVARCHAR(MAX) = CONCAT(
        N'USE ', QUOTENAME(@database_name),
        N'; EXEC dbo.DatastreamLogTruncationSafeguard @transaction_logs_retention_time = ',
        CONVERT(NVARCHAR(10), @transaction_logs_retention_time), N';'
    );
    DECLARE @active_start_time INT = CONVERT(INT, REPLACE(CONVERT(VARCHAR(8), GETDATE(), 108), ':', ''));
    DECLARE @delayed_start_time INT = CONVERT(
        INT,
        REPLACE(CONVERT(VARCHAR(8), DATEADD(MINUTE, @transaction_logs_retention_time / 2, GETDATE()), 108), ':', '')
    );

    IF @transaction_logs_retention_time <= 0
        THROW 50000, 'Retention time must be greater than zero minutes.', 1;

    BEGIN TRY
        EXEC msdb.dbo.sp_add_job
            @job_name = @job_name,
            @enabled = 1,
            @description = N'Keeps SQL Server transaction logs available for Datastream.';
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 14261
            THROW;
    END CATCH;

    BEGIN TRY
        EXEC msdb.dbo.sp_add_jobstep
            @job_name = @job_name,
            @step_name = N'Run_DatastreamLogTruncationSafeguard',
            @subsystem = N'TSQL',
            @command = @command;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 14261
            THROW;

        EXEC msdb.dbo.sp_update_jobstep
            @job_name = @job_name,
            @step_id = 1,
            @command = @command;
    END CATCH;

    BEGIN TRY
        EXEC msdb.dbo.sp_add_schedule
            @schedule_name = @schedule_name,
            @freq_type = 4,
            @freq_subday_type = 4,
            @freq_interval = 1,
            @freq_subday_interval = @transaction_logs_retention_time,
            @active_start_time = @active_start_time;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 14261
            THROW;
    END CATCH;

    BEGIN TRY
        EXEC msdb.dbo.sp_attach_schedule @job_name = @job_name, @schedule_name = @schedule_name;
    END TRY
    BEGIN CATCH
        IF ERROR_MESSAGE() NOT LIKE N'%already attached%'
            THROW;
    END CATCH;

    BEGIN TRY
        EXEC msdb.dbo.sp_add_schedule
            @schedule_name = @delayed_schedule_name,
            @freq_type = 4,
            @freq_subday_type = 4,
            @freq_interval = 1,
            @freq_subday_interval = @transaction_logs_retention_time,
            @active_start_time = @delayed_start_time;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 14261
            THROW;
    END CATCH;

    BEGIN TRY
        EXEC msdb.dbo.sp_attach_schedule @job_name = @job_name, @schedule_name = @delayed_schedule_name;
    END TRY
    BEGIN CATCH
        IF ERROR_MESSAGE() NOT LIKE N'%already attached%'
            THROW;
    END CATCH;

    BEGIN TRY
        EXEC msdb.dbo.sp_add_schedule
            @schedule_name = @startup_schedule_name,
            @freq_type = 64,
            @active_start_time = @active_start_time;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 14261
            THROW;
    END CATCH;

    BEGIN TRY
        EXEC msdb.dbo.sp_attach_schedule @job_name = @job_name, @schedule_name = @startup_schedule_name;
    END TRY
    BEGIN CATCH
        IF ERROR_MESSAGE() NOT LIKE N'%already attached%'
            THROW;
    END CATCH;

    BEGIN TRY
        EXEC msdb.dbo.sp_add_jobserver @job_name = @job_name, @server_name = @@SERVERNAME;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 14270
            THROW;
    END CATCH;

    BEGIN TRY
        EXEC msdb.dbo.sp_start_job @job_name = @job_name;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 22022
           OR ERROR_MESSAGE() NOT LIKE N'%already running%'
            THROW;
    END CATCH;
END;
GO
