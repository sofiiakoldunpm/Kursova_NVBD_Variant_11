/* Сховище даних Kursova_Payroll_DW, схема «зірка».
   3 таблиці фактів, 5 вимірів, SCD Type 2 у DimEmployee, секціонування за роками, columnstore. */
USE master;
GO
IF DB_ID(N'Kursova_Payroll_DW') IS NOT NULL
    THROW 50000, N'База Kursova_Payroll_DW уже існує. Спершу перейменуйте її або зробіть копію.', 1;
GO
DECLARE @data nvarchar(400) = CAST(SERVERPROPERTY('InstanceDefaultDataPath') AS nvarchar(400));
DECLARE @log  nvarchar(400) = CAST(SERVERPROPERTY('InstanceDefaultLogPath')  AS nvarchar(400));
DECLARE @sql nvarchar(max) = N'
CREATE DATABASE Kursova_Payroll_DW
ON PRIMARY (NAME = Kursova_DW_Data, FILENAME = N''' + @data + N'Kursova_Payroll_DW_Data.mdf'', SIZE = 256MB, FILEGROWTH = 128MB)
LOG ON     (NAME = Kursova_DW_Log,  FILENAME = N''' + @log  + N'Kursova_Payroll_DW_Log2.ldf'', SIZE = 256MB, FILEGROWTH = 128MB)
COLLATE Ukrainian_CI_AS;';
EXEC (@sql);
GO
ALTER DATABASE Kursova_Payroll_DW SET RECOVERY SIMPLE;
GO
USE Kursova_Payroll_DW;
GO
CREATE SCHEMA etl;
GO
CREATE SCHEMA stg;
GO
-- ===== Виміри =====
CREATE TABLE dbo.DimDate (
    DateKey       int NOT NULL CONSTRAINT PK_DimDate PRIMARY KEY,      -- yyyymmdd
    FullDate      date NOT NULL CONSTRAINT UQ_DimDate_Date UNIQUE,
    [Year]        smallint NOT NULL,
    [Quarter]     tinyint  NOT NULL,
    QuarterKey    int      NOT NULL,                                   -- yyyyq
    [Month]       tinyint  NOT NULL,
    MonthKey      int      NOT NULL,                                   -- yyyymm
    MonthName_    nvarchar(20) NOT NULL,
    [Day]         tinyint  NOT NULL,
    WeekNumber    tinyint  NOT NULL,                                   -- ISO-тиждень
    DayOfWeekNo   tinyint  NOT NULL,                                   -- 1 – понеділок
    DayOfWeekName nvarchar(12) NOT NULL,
    DayType       nvarchar(12) NOT NULL                                -- Робочий / Вихідний / Свято
);
CREATE TABLE dbo.DimDepartment (                                       -- SCD Type 1
    DepartmentKey  int IDENTITY(1,1) NOT NULL CONSTRAINT PK_DimDepartment PRIMARY KEY,
    DepartmentID   int NOT NULL CONSTRAINT UQ_DimDepartment_ID UNIQUE,
    DepartmentName nvarchar(100) NOT NULL,
    DepartmentType nvarchar(20)  NOT NULL
);
CREATE TABLE dbo.DimPosition (                                         -- SCD Type 1
    PositionKey      int IDENTITY(1,1) NOT NULL CONSTRAINT PK_DimPosition PRIMARY KEY,
    PositionID       int NOT NULL CONSTRAINT UQ_DimPosition_ID UNIQUE,
    PositionName     nvarchar(100) NOT NULL,
    PositionCategory nvarchar(30)  NOT NULL,
    BaseSalary       decimal(12,2) NOT NULL,
    SalaryBand       nvarchar(20)  NOT NULL                            -- похідна колонка ETL
);
CREATE TABLE dbo.DimEmployee (                                         -- SCD Type 2
    EmployeeKey     int IDENTITY(1,1) NOT NULL CONSTRAINT PK_DimEmployee PRIMARY KEY,
    EmployeeID      int NOT NULL,                                      -- бізнес-ключ
    PersonnelNumber nvarchar(7)   NOT NULL,
    FullName        nvarchar(190) NOT NULL,
    BirthDate       date NOT NULL,
    Generation      nvarchar(12)  NOT NULL,                            -- десятиліття народження
    HireDate        date NOT NULL,
    DismissalDate   date NULL,
    DepartmentID    int NOT NULL,                                      -- атрибути, зміна яких створює нову версію
    PositionID      int NOT NULL,
    Salary          decimal(12,2) NOT NULL,
    ValidFrom       date NOT NULL,
    ValidTo         date NULL,
    IsCurrent       bit  NOT NULL,
    CONSTRAINT UQ_DimEmployee_Version UNIQUE (EmployeeID, ValidFrom),
    CONSTRAINT CK_DimEmployee_Dates CHECK (ValidTo IS NULL OR ValidTo >= ValidFrom)
);
CREATE TABLE dbo.DimEventType (
    EventTypeKey  tinyint NOT NULL CONSTRAINT PK_DimEventType PRIMARY KEY,  -- 11–15 нарахування, 21–22 утримання, 31–32 виплати
    EventTypeName nvarchar(30) NOT NULL,                               -- група: Нарахування / Утримання / Виплата
    EventKindName nvarchar(50) NOT NULL CONSTRAINT UQ_DimEventType_Kind UNIQUE
);
GO
-- ===== Факти: секції за роками =====
CREATE PARTITION FUNCTION pfYear (int) AS RANGE RIGHT FOR VALUES
 (20160101,20170101,20180101,20190101,20200101,20210101,20220101,20230101,20240101,20250101,20260101,20270101);
CREATE PARTITION SCHEME psYear AS PARTITION pfYear ALL TO ([PRIMARY]);
GO
CREATE TABLE dbo.FactWorkTime (
    WorkTimeID    int NOT NULL,
    DateKey       int NOT NULL CONSTRAINT FK_FactWorkTime_Date       REFERENCES dbo.DimDate(DateKey),
    EmployeeKey   int NOT NULL CONSTRAINT FK_FactWorkTime_Employee   REFERENCES dbo.DimEmployee(EmployeeKey),
    EmployeeID    int NOT NULL,                                        -- для підрахунку унікальних працівників
    DepartmentKey int NOT NULL CONSTRAINT FK_FactWorkTime_Department REFERENCES dbo.DimDepartment(DepartmentKey),
    PositionKey   int NOT NULL CONSTRAINT FK_FactWorkTime_Position   REFERENCES dbo.DimPosition(PositionKey),
    HoursWorked   decimal(4,2) NOT NULL,
    HoursOvertime decimal(4,2) NOT NULL
) ON psYear(DateKey);
CREATE CLUSTERED COLUMNSTORE INDEX CCI_FactWorkTime ON dbo.FactWorkTime ON psYear(DateKey);

CREATE TABLE dbo.FactPayroll (
    EventTypeKey  tinyint NOT NULL CONSTRAINT FK_FactPayroll_EventType REFERENCES dbo.DimEventType(EventTypeKey),
    SourceID      int NOT NULL,
    DateKey       int NOT NULL CONSTRAINT FK_FactPayroll_Date       REFERENCES dbo.DimDate(DateKey),
    PeriodKey     int NOT NULL,                                        -- розрахунковий місяць, yyyymm
    EmployeeKey   int NOT NULL CONSTRAINT FK_FactPayroll_Employee   REFERENCES dbo.DimEmployee(EmployeeKey),
    EmployeeID    int NOT NULL,
    DepartmentKey int NOT NULL CONSTRAINT FK_FactPayroll_Department REFERENCES dbo.DimDepartment(DepartmentKey),
    PositionKey   int NOT NULL CONSTRAINT FK_FactPayroll_Position   REFERENCES dbo.DimPosition(PositionKey),
    Amount        decimal(12,2) NOT NULL
) ON psYear(DateKey);
CREATE CLUSTERED COLUMNSTORE INDEX CCI_FactPayroll ON dbo.FactPayroll ON psYear(DateKey);
-- точкові вибірки: відомості за період і картка працівника
CREATE INDEX IX_FactPayroll_Period   ON dbo.FactPayroll (PeriodKey, DepartmentKey) INCLUDE (EmployeeID, EventTypeKey, PositionKey, Amount) ON psYear(DateKey);
CREATE INDEX IX_FactPayroll_Employee ON dbo.FactPayroll (EmployeeID, PeriodKey) INCLUDE (EventTypeKey, Amount) ON psYear(DateKey);
CREATE INDEX IX_FactWorkTime_Employee ON dbo.FactWorkTime (EmployeeID, DateKey) INCLUDE (HoursWorked, HoursOvertime) ON psYear(DateKey);

CREATE TABLE dbo.FactDepartmentMonth (                                 -- агрегат, будує SSIS Aggregate
    MonthKey        int NOT NULL,
    DepartmentKey   int NOT NULL CONSTRAINT FK_FactDeptMonth_Department REFERENCES dbo.DimDepartment(DepartmentKey),
    EventTypeKey    tinyint NOT NULL CONSTRAINT FK_FactDeptMonth_EventType REFERENCES dbo.DimEventType(EventTypeKey),
    TotalAmount     decimal(18,2) NOT NULL,
    AvgAmount       decimal(18,2) NOT NULL,
    MaxAmount       decimal(12,2) NOT NULL,
    OperationsCount int NOT NULL,
    EmployeesCount  int NOT NULL,
    CONSTRAINT PK_FactDepartmentMonth PRIMARY KEY (MonthKey, DepartmentKey, EventTypeKey)
);
GO
-- ===== Проміжна область та аудит ETL =====
CREATE TABLE stg.TimesheetImport (
    PersonnelNumber nvarchar(7) NOT NULL, EmployeeID int NOT NULL, WorkDate date NOT NULL,
    HoursWorked decimal(4,2) NOT NULL, HoursOvertime decimal(4,2) NOT NULL, SourceFile nvarchar(260) NOT NULL
);
CREATE TABLE etl.PackageRun (
    RunID       int IDENTITY(1,1) NOT NULL CONSTRAINT PK_PackageRun PRIMARY KEY,
    PackageName nvarchar(100) NOT NULL,
    LoadMode    nvarchar(20) NULL,                                     -- Повне / Інкрементальне
    StartedAt   datetime2(0) NOT NULL CONSTRAINT DF_PackageRun_Start DEFAULT SYSDATETIME(),
    FinishedAt  datetime2(0) NULL,
    Status      nvarchar(20) NOT NULL CONSTRAINT DF_PackageRun_Status DEFAULT N'Виконується'
);
CREATE TABLE etl.StepLog (
    StepLogID  int IDENTITY(1,1) NOT NULL CONSTRAINT PK_StepLog PRIMARY KEY,
    RunID      int NOT NULL CONSTRAINT FK_StepLog_Run REFERENCES etl.PackageRun(RunID),
    StepName   nvarchar(200) NOT NULL,
    RowsLoaded int NOT NULL, RowsUpdated int NOT NULL, RowsRejected int NOT NULL,
    LoggedAt   datetime2(0) NOT NULL CONSTRAINT DF_StepLog_At DEFAULT SYSDATETIME()
);
CREATE TABLE etl.ErrorLog (
    ErrorLogID  int IDENTITY(1,1) NOT NULL CONSTRAINT PK_ErrorLog PRIMARY KEY,
    RunID       int NOT NULL, PackageName nvarchar(200) NOT NULL, SourceName nvarchar(200) NOT NULL,
    ErrorCode   int NOT NULL, ErrorDescription nvarchar(4000) NOT NULL,
    LoggedAt    datetime2(0) NOT NULL CONSTRAINT DF_ErrorLog_At DEFAULT SYSDATETIME()
);
CREATE TABLE etl.RejectedRows (
    RejectID  int IDENTITY(1,1) NOT NULL CONSTRAINT PK_RejectedRows PRIMARY KEY,
    RunID     int NOT NULL, SourceName nvarchar(60) NOT NULL, Reason nvarchar(100) NOT NULL, RowData nvarchar(400) NOT NULL,
    LoggedAt  datetime2(0) NOT NULL CONSTRAINT DF_RejectedRows_At DEFAULT SYSDATETIME()
);
CREATE TABLE etl.Watermark (                                           -- до якого ID джерело вже завантажене
    SourceTable sysname NOT NULL CONSTRAINT PK_Watermark PRIMARY KEY,
    LastID      int NOT NULL,
    UpdatedAt   datetime2(0) NOT NULL CONSTRAINT DF_Watermark_At DEFAULT SYSDATETIME()
);
INSERT etl.Watermark (SourceTable, LastID) VALUES ('WorkTime', 0), ('Accruals', 0), ('Deductions', 0), ('Payments', 0);
CREATE TABLE etl.Reconciliation (
    RunID int NOT NULL, Metric nvarchar(60) NOT NULL, SourceValue decimal(20,2) NOT NULL, WarehouseValue decimal(20,2) NOT NULL,
    IsMatch AS CAST(CASE WHEN SourceValue = WarehouseValue THEN 1 ELSE 0 END AS bit),
    CheckedAt datetime2(0) NOT NULL CONSTRAINT DF_Reconciliation_At DEFAULT SYSDATETIME()
);
GO
