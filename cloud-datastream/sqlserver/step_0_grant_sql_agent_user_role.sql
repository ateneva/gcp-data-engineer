USE msdb;
GO

GRANT SELECT ON OBJECT::dbo.sysschedules TO [SQLAgentUserRole];
GRANT SELECT ON OBJECT::dbo.sysjobschedules TO [SQLAgentUserRole];
GRANT SELECT ON OBJECT::dbo.sysjobs TO [SQLAgentUserRole];
GO
