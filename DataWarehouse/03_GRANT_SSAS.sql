/* Доступ служби Analysis Services до сховища (куб читає дані від імені служби) */
USE Kursova_Payroll_DW;
GO
DECLARE @svc sysname = (SELECT TOP (1) name FROM sys.server_principals WHERE name LIKE N'NT Service\MSOLAP$%'), @sql nvarchar(max);
IF @svc IS NULL THROW 50000, N'Не знайдено обліковий запис служби SSAS.', 1;
IF USER_ID(@svc) IS NULL BEGIN SET @sql = N'CREATE USER ' + QUOTENAME(@svc) + N' FOR LOGIN ' + QUOTENAME(@svc); EXEC (@sql); END;
SET @sql = N'ALTER ROLE db_datareader ADD MEMBER ' + QUOTENAME(@svc); EXEC (@sql);
GO