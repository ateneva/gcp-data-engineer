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

    DECLARE @schedule_id INT;

    SELECT TOP (1) @schedule_id = sch.schedule_id
    FROM msdb.dbo.sysschedules AS sch
    WHERE sch.name = @schedule_name
    ORDER BY CASE
        WHEN EXISTS (
            SELECT 1
            FROM msdb.dbo.sysjobschedules AS job_schedule
            INNER JOIN msdb.dbo.sysjobs AS job
                ON job.job_id = job_schedule.job_id
            WHERE job.name = @job_name
              AND job_schedule.schedule_id = sch.schedule_id
        ) THEN 0
        ELSE 1
    END, sch.schedule_id;

    IF @schedule_id IS NULL
    BEGIN
        BEGIN TRY
            EXEC msdb.dbo.sp_add_schedule
                @schedule_name = @schedule_name,
                @enabled = 1,
                @freq_type = 4,
                @freq_subday_type = 4,
                @freq_interval = 1,
                @freq_subday_interval = @transaction_logs_retention_time,
                @active_start_time = @active_start_time,
                @schedule_id = @schedule_id OUTPUT;
        END TRY
        BEGIN CATCH
            IF ERROR_NUMBER() <> 14261
                THROW;

            SET @schedule_id = NULL;

            SELECT TOP (1) @schedule_id = sch.schedule_id
            FROM msdb.dbo.sysschedules AS sch
            WHERE sch.name = @schedule_name
            ORDER BY CASE
                WHEN EXISTS (
                    SELECT 1
                    FROM msdb.dbo.sysjobschedules AS job_schedule
                    INNER JOIN msdb.dbo.sysjobs AS job
                        ON job.job_id = job_schedule.job_id
                    WHERE job.name = @job_name
                      AND job_schedule.schedule_id = sch.schedule_id
                ) THEN 0
                ELSE 1
            END, sch.schedule_id;
        END CATCH;
    END;

    IF @schedule_id IS NULL
        THROW 50000, 'Unable to find or create the Datastream retention schedule.', 1;

    IF EXISTS (SELECT 1 FROM msdb.dbo.sysjobs WHERE name = @job_name)
       AND NOT EXISTS (
           SELECT 1
           FROM msdb.dbo.sysjobschedules AS job_schedule
           INNER JOIN msdb.dbo.sysjobs AS job
               ON job.job_id = job_schedule.job_id
           WHERE job.name = @job_name
             AND job_schedule.schedule_id = @schedule_id
       )
    BEGIN
        BEGIN TRY
            EXEC msdb.dbo.sp_attach_schedule
                @job_name = @job_name,
                @schedule_id = @schedule_id;
        END TRY
        BEGIN CATCH
            IF NOT EXISTS (
                SELECT 1
                FROM msdb.dbo.sysjobschedules AS job_schedule
                INNER JOIN msdb.dbo.sysjobs AS job
                    ON job.job_id = job_schedule.job_id
                WHERE job.name = @job_name
                  AND job_schedule.schedule_id = @schedule_id
            )
                THROW;
        END CATCH;
    END;

    SET @schedule_id = NULL;

    SELECT TOP (1) @schedule_id = sch.schedule_id
    FROM msdb.dbo.sysschedules AS sch
    WHERE sch.name = @delayed_schedule_name
    ORDER BY CASE
        WHEN EXISTS (
            SELECT 1
            FROM msdb.dbo.sysjobschedules AS job_schedule
            INNER JOIN msdb.dbo.sysjobs AS job
                ON job.job_id = job_schedule.job_id
            WHERE job.name = @job_name
              AND job_schedule.schedule_id = sch.schedule_id
        ) THEN 0
        ELSE 1
    END, sch.schedule_id;

    IF @schedule_id IS NULL
    BEGIN
        BEGIN TRY
            EXEC msdb.dbo.sp_add_schedule
                @schedule_name = @delayed_schedule_name,
                @enabled = 1,
                @freq_type = 4,
                @freq_subday_type = 4,
                @freq_interval = 1,
                @freq_subday_interval = @transaction_logs_retention_time,
                @active_start_time = @delayed_start_time,
                @schedule_id = @schedule_id OUTPUT;
        END TRY
        BEGIN CATCH
            IF ERROR_NUMBER() <> 14261
                THROW;

            SET @schedule_id = NULL;

            SELECT TOP (1) @schedule_id = sch.schedule_id
            FROM msdb.dbo.sysschedules AS sch
            WHERE sch.name = @delayed_schedule_name
            ORDER BY CASE
                WHEN EXISTS (
                    SELECT 1
                    FROM msdb.dbo.sysjobschedules AS job_schedule
                    INNER JOIN msdb.dbo.sysjobs AS job
                        ON job.job_id = job_schedule.job_id
                    WHERE job.name = @job_name
                      AND job_schedule.schedule_id = sch.schedule_id
                ) THEN 0
                ELSE 1
            END, sch.schedule_id;
        END CATCH;
    END;

    IF @schedule_id IS NULL
        THROW 50000, 'Unable to find or create the delayed Datastream retention schedule.', 1;

    IF EXISTS (SELECT 1 FROM msdb.dbo.sysjobs WHERE name = @job_name)
       AND NOT EXISTS (
           SELECT 1
           FROM msdb.dbo.sysjobschedules AS job_schedule
           INNER JOIN msdb.dbo.sysjobs AS job
               ON job.job_id = job_schedule.job_id
           WHERE job.name = @job_name
             AND job_schedule.schedule_id = @schedule_id
       )
    BEGIN
        BEGIN TRY
            EXEC msdb.dbo.sp_attach_schedule
                @job_name = @job_name,
                @schedule_id = @schedule_id;
        END TRY
        BEGIN CATCH
            IF NOT EXISTS (
                SELECT 1
                FROM msdb.dbo.sysjobschedules AS job_schedule
                INNER JOIN msdb.dbo.sysjobs AS job
                    ON job.job_id = job_schedule.job_id
                WHERE job.name = @job_name
                  AND job_schedule.schedule_id = @schedule_id
            )
                THROW;
        END CATCH;
    END;

    SET @schedule_id = NULL;

    SELECT TOP (1) @schedule_id = sch.schedule_id
    FROM msdb.dbo.sysschedules AS sch
    WHERE sch.name = @startup_schedule_name
    ORDER BY CASE
        WHEN EXISTS (
            SELECT 1
            FROM msdb.dbo.sysjobschedules AS job_schedule
            INNER JOIN msdb.dbo.sysjobs AS job
                ON job.job_id = job_schedule.job_id
            WHERE job.name = @job_name
              AND job_schedule.schedule_id = sch.schedule_id
        ) THEN 0
        ELSE 1
    END, sch.schedule_id;

    IF @schedule_id IS NULL
    BEGIN
        BEGIN TRY
            EXEC msdb.dbo.sp_add_schedule
                @schedule_name = @startup_schedule_name,
                @enabled = 1,
                @freq_type = 64,
                @active_start_time = @active_start_time,
                @schedule_id = @schedule_id OUTPUT;
        END TRY
        BEGIN CATCH
            IF ERROR_NUMBER() <> 14261
                THROW;

            SET @schedule_id = NULL;

            SELECT TOP (1) @schedule_id = sch.schedule_id
            FROM msdb.dbo.sysschedules AS sch
            WHERE sch.name = @startup_schedule_name
            ORDER BY CASE
                WHEN EXISTS (
                    SELECT 1
                    FROM msdb.dbo.sysjobschedules AS job_schedule
                    INNER JOIN msdb.dbo.sysjobs AS job
                        ON job.job_id = job_schedule.job_id
                    WHERE job.name = @job_name
                      AND job_schedule.schedule_id = sch.schedule_id
                ) THEN 0
                ELSE 1
            END, sch.schedule_id;
        END CATCH;
    END;

    IF @schedule_id IS NULL
        THROW 50000, 'Unable to find or create the Datastream startup schedule.', 1;

    IF EXISTS (SELECT 1 FROM msdb.dbo.sysjobs WHERE name = @job_name)
       AND NOT EXISTS (
           SELECT 1
           FROM msdb.dbo.sysjobschedules AS job_schedule
           INNER JOIN msdb.dbo.sysjobs AS job
               ON job.job_id = job_schedule.job_id
           WHERE job.name = @job_name
             AND job_schedule.schedule_id = @schedule_id
       )
    BEGIN
        BEGIN TRY
            EXEC msdb.dbo.sp_attach_schedule
                @job_name = @job_name,
                @schedule_id = @schedule_id;
        END TRY
        BEGIN CATCH
            IF NOT EXISTS (
                SELECT 1
                FROM msdb.dbo.sysjobschedules AS job_schedule
                INNER JOIN msdb.dbo.sysjobs AS job
                    ON job.job_id = job_schedule.job_id
                WHERE job.name = @job_name
                  AND job_schedule.schedule_id = @schedule_id
            )
                THROW;
        END CATCH;
    END;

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
