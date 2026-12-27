/* Таблиці та первинні ключі. FOREIGN KEY, CHECK, UNIQUE – у CREATE_CONSTRAINTS.sql */
USE Kursova_Payroll;
GO
-- ===== Довідники =====
CREATE TABLE dbo.Departments (
    DepartmentID    int IDENTITY(1,1) NOT NULL,
    DepartmentName  nvarchar(100) NOT NULL,
    DepartmentType  nvarchar(20)  NOT NULL,      -- Офіс / Технічний / Виробництво
    CONSTRAINT PK_Departments PRIMARY KEY (DepartmentID)
);
CREATE TABLE dbo.Positions (
    PositionID       int IDENTITY(1,1) NOT NULL,
    PositionName     nvarchar(100) NOT NULL,
    PositionCategory nvarchar(30)  NOT NULL,     -- Керівники / Фахівці / Службовці / Робітники
    BaseSalary       decimal(12,2) NOT NULL,     -- чинний посадовий оклад, грн
    CONSTRAINT PK_Positions PRIMARY KEY (PositionID)
);
CREATE TABLE dbo.VacationTypes (
    VacationTypeID   tinyint NOT NULL,
    VacationTypeName nvarchar(50) NOT NULL,
    PayRate          decimal(4,2) NOT NULL,      -- частка середнього заробітку, 0..1
    CONSTRAINT PK_VacationTypes PRIMARY KEY (VacationTypeID)
);
CREATE TABLE dbo.AccrualTypes (
    AccrualTypeID    tinyint NOT NULL,
    AccrualTypeName  nvarchar(50) NOT NULL,
    IsCalculated     bit NOT NULL,               -- 1 – розраховує usp_CalculatePayroll
    CONSTRAINT PK_AccrualTypes PRIMARY KEY (AccrualTypeID)
);
CREATE TABLE dbo.DeductionTypes (
    DeductionTypeID   tinyint NOT NULL,
    DeductionTypeName nvarchar(50) NOT NULL,
    CONSTRAINT PK_DeductionTypes PRIMARY KEY (DeductionTypeID)
);
CREATE TABLE dbo.DeductionRates (                -- історія ставок податків
    DeductionTypeID  tinyint NOT NULL,
    ValidFrom        date NOT NULL,
    Rate             decimal(6,4) NOT NULL,
    CONSTRAINT PK_DeductionRates PRIMARY KEY (DeductionTypeID, ValidFrom)
);
CREATE TABLE dbo.WorkCalendar (                  -- виробничий календар
    CalendarDate  date NOT NULL,
    IsWorkingDay  bit NOT NULL,
    IsHoliday     bit NOT NULL,
    HolidayName   nvarchar(60) NULL,
    CONSTRAINT PK_WorkCalendar PRIMARY KEY (CalendarDate)
);
-- ===== Основні сутності =====
CREATE TABLE dbo.Employees (
    EmployeeID      int IDENTITY(1,1) NOT NULL,
    PersonnelNumber char(7)       NOT NULL,      -- табельний номер
    LastName        nvarchar(60)  NOT NULL,
    FirstName       nvarchar(60)  NOT NULL,
    MiddleName      nvarchar(60)  NULL,
    BirthDate       date          NOT NULL,
    HireDate        date          NOT NULL,
    DismissalDate   date          NULL,
    DepartmentID    int           NOT NULL,      -- поточний підрозділ
    PositionID      int           NOT NULL,      -- поточна посада
    CONSTRAINT PK_Employees PRIMARY KEY (EmployeeID)
);
CREATE TABLE dbo.EmployeePositionHistory (
    HistoryID    bigint IDENTITY(1,1) NOT NULL,
    EmployeeID   int  NOT NULL,
    DepartmentID int  NOT NULL,
    PositionID   int  NOT NULL,
    StartDate    date NOT NULL,
    EndDate      date NULL,
    Salary       decimal(12,2) NOT NULL,
    CONSTRAINT PK_EmployeePositionHistory PRIMARY KEY (HistoryID)
);
CREATE TABLE dbo.Vacations (
    VacationID     int IDENTITY(1,1) NOT NULL,
    EmployeeID     int  NOT NULL,
    VacationTypeID tinyint NOT NULL,
    StartDate      date NOT NULL,
    EndDate        date NOT NULL,
    CONSTRAINT PK_Vacations PRIMARY KEY (VacationID)
);
-- ===== Операційні таблиці =====
CREATE TABLE dbo.WorkTime (
    WorkTimeID    bigint IDENTITY(1,1) NOT NULL,
    EmployeeID    int  NOT NULL,
    WorkDate      date NOT NULL,
    HoursWorked   decimal(4,2) NOT NULL,
    HoursOvertime decimal(4,2) NOT NULL CONSTRAINT DF_WorkTime_Overtime DEFAULT 0,
    CONSTRAINT PK_WorkTime PRIMARY KEY (WorkTimeID)
);
CREATE TABLE dbo.Accruals (
    AccrualID     bigint IDENTITY(1,1) NOT NULL,
    EmployeeID    int  NOT NULL,
    PayPeriod     date NOT NULL,                 -- перший день розрахункового місяця
    AccrualDate   date NOT NULL,
    AccrualTypeID tinyint NOT NULL,
    Amount        decimal(12,2) NOT NULL,
    CONSTRAINT PK_Accruals PRIMARY KEY (AccrualID)
);
CREATE TABLE dbo.Deductions (
    DeductionID     bigint IDENTITY(1,1) NOT NULL,
    EmployeeID      int  NOT NULL,
    PayPeriod       date NOT NULL,
    DeductionDate   date NOT NULL,
    DeductionTypeID tinyint NOT NULL,
    Amount          decimal(12,2) NOT NULL,
    CONSTRAINT PK_Deductions PRIMARY KEY (DeductionID)
);
CREATE TABLE dbo.Payments (
    PaymentID     bigint IDENTITY(1,1) NOT NULL,
    EmployeeID    int  NOT NULL,
    PayPeriod     date NOT NULL,
    PaymentDate   date NOT NULL,
    PaymentKind   nvarchar(20) NOT NULL,         -- Аванс / Зарплата
    PaymentMethod nvarchar(30) NOT NULL,
    Amount        decimal(12,2) NOT NULL,
    CONSTRAINT PK_Payments PRIMARY KEY (PaymentID)
);
-- ===== Аудит =====
CREATE TABLE dbo.PayrollAudit (
    AuditID    bigint IDENTITY(1,1) NOT NULL,
    TableName  sysname NOT NULL,
    RecordID   bigint NOT NULL,
    EmployeeID int NOT NULL,
    ActionType char(1) NOT NULL,                 -- U / D
    OldAmount  decimal(12,2) NULL,
    NewAmount  decimal(12,2) NULL,
    ChangedAt  datetime2(0) NOT NULL CONSTRAINT DF_PayrollAudit_At DEFAULT SYSDATETIME(),
    ChangedBy  sysname NOT NULL CONSTRAINT DF_PayrollAudit_By DEFAULT ORIGINAL_LOGIN(),
    CONSTRAINT PK_PayrollAudit PRIMARY KEY (AuditID)
);
GO
