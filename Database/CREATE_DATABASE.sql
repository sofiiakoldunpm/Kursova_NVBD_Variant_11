/* Курсова НВБД, варіант 11 «Оплата праці».
   Створення транзакційної бази (OLTP). Наявну базу скрипт не видаляє. */
USE master;
GO
IF DB_ID(N'Kursova_Payroll') IS NOT NULL
    THROW 50000, N'База Kursova_Payroll уже існує. Спершу перейменуйте її або зробіть копію.', 1;
GO
DECLARE @data nvarchar(400) = CAST(SERVERPROPERTY('InstanceDefaultDataPath') AS nvarchar(400));
DECLARE @log  nvarchar(400) = CAST(SERVERPROPERTY('InstanceDefaultLogPath')  AS nvarchar(400));
DECLARE @sql nvarchar(max) = N'
CREATE DATABASE Kursova_Payroll
ON PRIMARY (NAME = Kursova_Payroll_Data, FILENAME = N''' + @data + N'Kursova_Payroll_Data.mdf'', SIZE = 512MB, FILEGROWTH = 128MB)
LOG ON     (NAME = Kursova_Payroll_Log,  FILENAME = N''' + @log  + N'Kursova_Payroll_Log2.ldf'', SIZE = 256MB, FILEGROWTH = 128MB)
COLLATE Ukrainian_CI_AS;';
EXEC (@sql);
GO
ALTER DATABASE Kursova_Payroll SET RECOVERY SIMPLE;
GO
