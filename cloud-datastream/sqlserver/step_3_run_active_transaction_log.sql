DECLARE @transaction_logs_retention_time INT = 3600;
DECLARE @database_name SYSNAME = DB_NAME();
DECLARE @job_name SYSNAME = CONCAT(@database_name, N'_DatastreamLogTruncationSafeguard');
DECLARE @agent_session_id INT = (SELECT MAX(session_id) FROM msdb.dbo.syssessions);

IF NOT EXISTS (
    SELECT 1
    FROM msdb.dbo.sysjobactivity AS activity
    INNER JOIN msdb.dbo.sysjobs AS job ON job.job_id = activity.job_id
    WHERE activity.session_id = @agent_session_id
      AND job.name = @job_name
      AND activity.start_execution_date IS NOT NULL
      AND activity.stop_execution_date IS NULL
)
BEGIN
    EXEC dbo.SetUpDatastreamJob
        @transaction_logs_retention_time = @transaction_logs_retention_time;
END;
