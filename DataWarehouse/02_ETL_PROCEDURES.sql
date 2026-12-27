/* Службові процедури, які викликають пакети SSIS */
USE Kursova_Payroll_DW;
GO
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
CREATE OR ALTER PROCEDURE etl.usp_StartRun @PackageName nvarchar(100) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @mode nvarchar(20) = IIF(EXISTS (SELECT 1 FROM etl.Watermark WHERE LastID > 0), N'Інкрементальне', N'Повне');
    INSERT etl.PackageRun (PackageName, LoadMode) VALUES (@PackageName, @mode);
    SELECT CAST(SCOPE_IDENTITY() AS int) AS RunID, @mode AS LoadMode;
END;
GO
CREATE OR ALTER PROCEDURE etl.usp_FinishRun @RunID int AS
BEGIN
    SET NOCOUNT ON;
    UPDATE etl.PackageRun SET FinishedAt = SYSDATETIME(),
           Status = IIF(EXISTS (SELECT 1 FROM etl.ErrorLog WHERE RunID = @RunID), N'З помилками', N'Успішно')
    WHERE RunID = @RunID;
END;
GO
CREATE OR ALTER PROCEDURE etl.usp_LogError
    @RunID int, @PackageName nvarchar(200), @SourceName nvarchar(200), @ErrorCode int, @ErrorDescription nvarchar(4000) AS
BEGIN
    SET NOCOUNT ON;
    INSERT etl.ErrorLog (RunID, PackageName, SourceName, ErrorCode, ErrorDescription)
    VALUES (@RunID, @PackageName, @SourceName, @ErrorCode, @ErrorDescription);
    UPDATE etl.PackageRun SET Status = N'Помилка', FinishedAt = SYSDATETIME() WHERE RunID = @RunID;
END;
GO
CREATE OR ALTER PROCEDURE etl.usp_LogStep @RunID int, @StepName nvarchar(200), @Loaded int, @Updated int, @Rejected int AS
BEGIN
    SET NOCOUNT ON;
    INSERT etl.StepLog (RunID, StepName, RowsLoaded, RowsUpdated, RowsRejected) VALUES (@RunID, @StepName, @Loaded, @Updated, @Rejected);
END;
GO
-- Статичні виміри: календар і види операцій
CREATE OR ALTER PROCEDURE etl.usp_LoadStaticDimensions AS
BEGIN
    SET NOCOUNT, XACT_ABORT ON;
    INSERT dbo.DimDate (DateKey, FullDate, [Year], [Quarter], QuarterKey, [Month], MonthKey, MonthName_, [Day], WeekNumber, DayOfWeekNo, DayOfWeekName, DayType)
    SELECT YEAR(d) * 10000 + MONTH(d) * 100 + DAY(d), d, YEAR(d), DATEPART(QUARTER, d), YEAR(d) * 10 + DATEPART(QUARTER, d), MONTH(d), YEAR(d) * 100 + MONTH(d),
           CHOOSE(MONTH(d), N'Січень', N'Лютий', N'Березень', N'Квітень', N'Травень', N'Червень', N'Липень', N'Серпень', N'Вересень', N'Жовтень', N'Листопад', N'Грудень'),
           DAY(d), DATEPART(ISO_WEEK, d), w.n + 1,
           CHOOSE(w.n + 1, N'Понеділок', N'Вівторок', N'Середа', N'Четвер', N'П''ятниця', N'Субота', N'Неділя'),
           CASE WHEN c.IsWorkingDay = 1 THEN N'Робочий' WHEN c.IsHoliday = 1 THEN N'Свято' ELSE N'Вихідний' END
    FROM Kursova_Payroll.dbo.WorkCalendar c
    CROSS APPLY (SELECT c.CalendarDate AS d) x CROSS APPLY (SELECT DATEDIFF(DAY, '19000101', d) % 7 AS n) w
    WHERE d >= '2016-01-01' AND NOT EXISTS (SELECT 1 FROM dbo.DimDate t WHERE t.FullDate = c.CalendarDate);

    ;WITH s AS (
        SELECT 10 + AccrualTypeID AS k, N'Нарахування' AS g, AccrualTypeName AS n FROM Kursova_Payroll.dbo.AccrualTypes
        UNION ALL SELECT 20 + DeductionTypeID, N'Утримання', DeductionTypeName FROM Kursova_Payroll.dbo.DeductionTypes
        UNION ALL SELECT 31, N'Виплата', N'Аванс' UNION ALL SELECT 32, N'Виплата', N'Зарплата')
    MERGE dbo.DimEventType t USING s ON t.EventTypeKey = s.k
    WHEN MATCHED AND t.EventKindName <> s.n THEN UPDATE SET EventKindName = s.n
    WHEN NOT MATCHED THEN INSERT (EventTypeKey, EventTypeName, EventKindName) VALUES (s.k, s.g, s.n);
END;
GO
/* Порції табеля для Foreach Loop. Спершу прибирає рядки, що лишилися після збою
   (їхній ID більший за watermark), тому повторний запуск не створює дублів. */
CREATE OR ALTER PROCEDURE etl.usp_PrepareWorkTime @BatchSize int = 500000 AS
BEGIN
    SET NOCOUNT, XACT_ABORT ON;
    DECLARE @wm int = (SELECT LastID FROM etl.Watermark WHERE SourceTable = 'WorkTime');
    IF @wm = 0 TRUNCATE TABLE dbo.FactWorkTime; ELSE DELETE dbo.FactWorkTime WHERE WorkTimeID > @wm;
    DECLARE @max int = (SELECT ISNULL(MAX(WorkTimeID), 0) FROM Kursova_Payroll.dbo.WorkTime);
    SELECT CAST(@wm + value * @BatchSize AS int) AS FromID,
           CAST(IIF(@wm + (value + 1) * @BatchSize > @max, @max, @wm + (value + 1) * @BatchSize) AS int) AS ToID
    FROM GENERATE_SERIES(0, IIF(@max > @wm, (@max - @wm - 1) / @BatchSize, 0)) WHERE @max > @wm;
END;
GO
CREATE OR ALTER PROCEDURE etl.usp_CommitWorkTime @ToID int AS
    UPDATE etl.Watermark SET LastID = @ToID, UpdatedAt = SYSDATETIME() WHERE SourceTable = 'WorkTime';
GO
-- Межі інкременту для нарахувань, утримань і виплат
CREATE OR ALTER PROCEDURE etl.usp_PreparePayroll AS
BEGIN
    SET NOCOUNT, XACT_ABORT ON;
    DECLARE @a int, @d int, @p int;
    SELECT @a = MAX(IIF(SourceTable = 'Accruals', LastID, NULL)), @d = MAX(IIF(SourceTable = 'Deductions', LastID, NULL)),
           @p = MAX(IIF(SourceTable = 'Payments', LastID, NULL)) FROM etl.Watermark;
    IF @a + @d + @p = 0 TRUNCATE TABLE dbo.FactPayroll;
    ELSE DELETE dbo.FactPayroll WHERE (EventTypeKey BETWEEN 11 AND 19 AND SourceID > @a) OR (EventTypeKey BETWEEN 21 AND 29 AND SourceID > @d) OR (EventTypeKey > 30 AND SourceID > @p);
    SELECT @a AS A0, @d AS D0, @p AS P0,
           CAST((SELECT ISNULL(MAX(AccrualID),   0) FROM Kursova_Payroll.dbo.Accruals)   AS int) AS A1,
           CAST((SELECT ISNULL(MAX(DeductionID), 0) FROM Kursova_Payroll.dbo.Deductions) AS int) AS D1,
           CAST((SELECT ISNULL(MAX(PaymentID),   0) FROM Kursova_Payroll.dbo.Payments)   AS int) AS P1;
END;
GO
CREATE OR ALTER PROCEDURE etl.usp_CommitPayroll @A1 int, @D1 int, @P1 int AS
    UPDATE etl.Watermark SET UpdatedAt = SYSDATETIME(), LastID = CASE SourceTable WHEN 'Accruals' THEN @A1 WHEN 'Deductions' THEN @D1 ELSE @P1 END
    WHERE SourceTable IN ('Accruals', 'Deductions', 'Payments');
GO
-- Обслуговування після завантаження: стиснення columnstore і статистика
CREATE OR ALTER PROCEDURE etl.usp_Optimize AS
BEGIN
    SET NOCOUNT ON;
    ALTER INDEX CCI_FactWorkTime ON dbo.FactWorkTime REORGANIZE WITH (COMPRESS_ALL_ROW_GROUPS = ON);
    ALTER INDEX CCI_FactPayroll  ON dbo.FactPayroll  REORGANIZE WITH (COMPRESS_ALL_ROW_GROUPS = ON);
    EXEC sys.sp_updatestats;
END;
GO
/* Перенесення очищеного табеля з файлів терміналів до облікової бази.
   Рядки, що порушують бізнес-правила, потрапляють до etl.RejectedRows. */
CREATE OR ALTER PROCEDURE etl.usp_ApplyTimesheetImport @RunID int AS
BEGIN
    SET NOCOUNT, XACT_ABORT ON;
    SELECT s.*, CASE
        WHEN s.WorkDate < e.HireDate OR s.WorkDate > e.DismissalDate THEN N'Поза періодом роботи'
        WHEN EXISTS (SELECT 1 FROM Kursova_Payroll.dbo.Vacations v WHERE v.EmployeeID = s.EmployeeID AND s.WorkDate BETWEEN v.StartDate AND v.EndDate) THEN N'Працівник у відпустці'
        WHEN EXISTS (SELECT 1 FROM Kursova_Payroll.dbo.WorkTime w WHERE w.EmployeeID = s.EmployeeID AND w.WorkDate = s.WorkDate) THEN N'День уже обліковано'
        WHEN ROW_NUMBER() OVER (PARTITION BY s.EmployeeID, s.WorkDate ORDER BY s.HoursWorked DESC) > 1 THEN N'Дублікат працівника й дати'
        END AS Reason
    INTO #x FROM stg.TimesheetImport s JOIN Kursova_Payroll.dbo.Employees e ON e.EmployeeID = s.EmployeeID;
    BEGIN TRAN;
    INSERT etl.RejectedRows (RunID, SourceName, Reason, RowData)
    SELECT @RunID, N'Бізнес-правила', Reason, CONCAT_WS(N'; ', PersonnelNumber, WorkDate, HoursWorked) FROM #x WHERE Reason IS NOT NULL;
    DECLARE @bad int = @@ROWCOUNT, @ok int;
    INSERT Kursova_Payroll.dbo.WorkTime (EmployeeID, WorkDate, HoursWorked, HoursOvertime)
    SELECT EmployeeID, WorkDate, HoursWorked, HoursOvertime FROM #x WHERE Reason IS NULL ORDER BY WorkDate, EmployeeID;
    SET @ok = @@ROWCOUNT;
    COMMIT;
    EXEC etl.usp_LogStep @RunID, N'Перенесення табеля до облікової бази', @ok, 0, @bad;
END;
GO
