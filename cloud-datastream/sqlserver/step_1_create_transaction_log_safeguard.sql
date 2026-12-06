IF OBJECT_ID(N'dbo.gcp_datastream_truncation_safeguard', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.gcp_datastream_truncation_safeguard (
        id INT IDENTITY(1,1) PRIMARY KEY,
        CreatedDate DATETIME NOT NULL DEFAULT GETDATE(),
        char_column CHAR(8) NOT NULL
    );
END;
GO

CREATE OR ALTER PROCEDURE dbo.DatastreamLogTruncationSafeguard
    @transaction_logs_retention_time INT
AS
BEGIN
    SET NOCOUNT ON;

    IF @transaction_logs_retention_time <= 0
        THROW 50000, 'Retention time must be greater than zero minutes.', 1;

    DECLARE @remaining_seconds BIGINT = CONVERT(BIGINT, @transaction_logs_retention_time) * 60;
    DECLARE @wait_seconds INT;
    DECLARE @wait_delay TIME(0);

    BEGIN TRY
        BEGIN TRANSACTION;

        INSERT INTO dbo.gcp_datastream_truncation_safeguard (char_column)
        VALUES ('active');

        WHILE @remaining_seconds > 0
        BEGIN
            SET @wait_seconds = CASE
                WHEN @remaining_seconds > 86399 THEN 86399
                ELSE CONVERT(INT, @remaining_seconds)
            END;
            SET @wait_delay = CONVERT(
                TIME(0),
                DATEADD(SECOND, @wait_seconds, CONVERT(DATETIME, '00:00:00', 108))
            );

            WAITFOR DELAY @wait_delay;
            SET @remaining_seconds -= @wait_seconds;
        END;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
