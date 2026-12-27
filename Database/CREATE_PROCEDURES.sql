/* Функції та збережені процедури */
USE Kursova_Payroll;
GO
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
-- Норма робочих годин за місяць
CREATE OR ALTER FUNCTION dbo.fn_MonthNormHours (@PayPeriod date) RETURNS int AS
BEGIN
    RETURN (SELECT COUNT(*) * 8 FROM dbo.WorkCalendar
            WHERE CalendarDate BETWEEN @PayPeriod AND EOMONTH(@PayPeriod) AND IsWorkingDay = 1);
END;
GO
-- Борг підприємства перед працівником на дату
CREATE OR ALTER FUNCTION dbo.fn_EmployeeDebt (@EmployeeID int, @OnDate date) RETURNS decimal(14,2) AS
BEGIN
    RETURN ISNULL((SELECT SUM(Amount) FROM dbo.Accruals   WHERE EmployeeID = @EmployeeID AND AccrualDate   <= @OnDate), 0)
         - ISNULL((SELECT SUM(Amount) FROM dbo.Deductions WHERE EmployeeID = @EmployeeID AND DeductionDate <= @OnDate), 0)
         - ISNULL((SELECT SUM(Amount) FROM dbo.Payments   WHERE EmployeeID = @EmployeeID AND PaymentDate   <= @OnDate), 0);
END;
GO
-- Розрахунковий листок: підсумки працівників за період
CREATE OR ALTER FUNCTION dbo.fn_PayrollByPeriod (@PayPeriod date) RETURNS TABLE AS RETURN
    SELECT a.EmployeeID, a.Accrued, ISNULL(d.Deducted, 0) AS Deducted,
           a.Accrued - ISNULL(d.Deducted, 0) AS NetPay, ISNULL(p.Paid, 0) AS Paid,
           a.Accrued - ISNULL(d.Deducted, 0) - ISNULL(p.Paid, 0) AS Debt
    FROM      (SELECT EmployeeID, SUM(Amount) Accrued  FROM dbo.Accruals   WHERE PayPeriod = @PayPeriod GROUP BY EmployeeID) a
    LEFT JOIN (SELECT EmployeeID, SUM(Amount) Deducted FROM dbo.Deductions WHERE PayPeriod = @PayPeriod GROUP BY EmployeeID) d ON d.EmployeeID = a.EmployeeID
    LEFT JOIN (SELECT EmployeeID, SUM(Amount) Paid     FROM dbo.Payments   WHERE PayPeriod = @PayPeriod GROUP BY EmployeeID) p ON p.EmployeeID = a.EmployeeID;
GO
-- Прийняти працівника (історію створює тригер)
CREATE OR ALTER PROCEDURE dbo.usp_HireEmployee
    @LastName nvarchar(60), @FirstName nvarchar(60), @MiddleName nvarchar(60) = NULL,
    @BirthDate date, @HireDate date, @DepartmentID int, @PositionID int, @EmployeeID int OUTPUT
AS
BEGIN
    SET NOCOUNT, XACT_ABORT ON;
    BEGIN TRAN;
    DECLARE @n int = (SELECT ISNULL(MAX(CAST(PersonnelNumber AS int)), 0) + 1 FROM dbo.Employees WITH (TABLOCKX, HOLDLOCK));
    INSERT dbo.Employees (PersonnelNumber, LastName, FirstName, MiddleName, BirthDate, HireDate, DepartmentID, PositionID)
    VALUES (RIGHT(CONCAT('0000000', @n), 7), @LastName, @FirstName, @MiddleName, @BirthDate, @HireDate, @DepartmentID, @PositionID);
    -- @@IDENTITY змінив би тригер, тому SCOPE_IDENTITY()
    SET @EmployeeID = SCOPE_IDENTITY();
    COMMIT;
END;
GO
-- Перевести на іншу посаду або в інший підрозділ
CREATE OR ALTER PROCEDURE dbo.usp_TransferEmployee @EmployeeID int, @DepartmentID int, @PositionID int AS
BEGIN
    SET NOCOUNT, XACT_ABORT ON;
    UPDATE dbo.Employees SET DepartmentID = @DepartmentID, PositionID = @PositionID
    WHERE EmployeeID = @EmployeeID AND DismissalDate IS NULL;
    IF @@ROWCOUNT = 0 THROW 50010, N'Працівника не знайдено або його звільнено.', 1;
END;
GO
-- Звільнити
CREATE OR ALTER PROCEDURE dbo.usp_DismissEmployee @EmployeeID int, @DismissalDate date AS
BEGIN
    SET NOCOUNT, XACT_ABORT ON;
    IF EXISTS (SELECT 1 FROM dbo.WorkTime WHERE EmployeeID = @EmployeeID AND WorkDate > @DismissalDate)
        THROW 50011, N'Після дати звільнення є облікований робочий час.', 1;
    UPDATE dbo.Employees SET DismissalDate = @DismissalDate WHERE EmployeeID = @EmployeeID AND DismissalDate IS NULL;
    IF @@ROWCOUNT = 0 THROW 50010, N'Працівника не знайдено або його звільнено.', 1;
END;
GO
/* Розрахунок місяця для всіх працівників: оклад, надурочні, відпускні, лікарняні, податки.
   Премії (IsCalculated = 0) вносяться окремо до запуску й враховуються в податках.
   Повторний запуск перераховує місяць, якщо остаточних виплат ще не було. */
CREATE OR ALTER PROCEDURE dbo.usp_CalculatePayroll @PayPeriod date AS
BEGIN
    SET NOCOUNT, XACT_ABORT ON;
    DECLARE @end date = EOMONTH(@PayPeriod), @norm int = dbo.fn_MonthNormHours(@PayPeriod);
    IF DAY(@PayPeriod) <> 1 THROW 50012, N'Період має бути першим днем місяця.', 1;
    IF ISNULL(@norm, 0) = 0 THROW 50013, N'Для місяця немає виробничого календаря.', 1;
    IF EXISTS (SELECT 1 FROM dbo.Payments WHERE PayPeriod = @PayPeriod AND PaymentKind = N'Зарплата')
        THROW 50014, N'Місяць уже виплачено, перерахунок заборонено.', 1;

    BEGIN TRAN;
    DELETE dbo.Deductions WHERE PayPeriod = @PayPeriod;
    DELETE a FROM dbo.Accruals a JOIN dbo.AccrualTypes t ON t.AccrualTypeID = a.AccrualTypeID
    WHERE a.PayPeriod = @PayPeriod AND t.IsCalculated = 1;

    -- оклад, що діяв наприкінці місяця (або на дату звільнення)
    SELECT EmployeeID, Salary INTO #sal
    FROM (SELECT EmployeeID, Salary, ROW_NUMBER() OVER (PARTITION BY EmployeeID ORDER BY StartDate DESC) rn
          FROM dbo.EmployeePositionHistory
          WHERE StartDate <= @end AND (EndDate IS NULL OR EndDate >= @PayPeriod)) h
    WHERE rn = 1;

    INSERT dbo.Accruals (EmployeeID, PayPeriod, AccrualDate, AccrualTypeID, Amount)
    SELECT w.EmployeeID, @PayPeriod, @end, x.TypeID, x.Amount
    FROM (SELECT EmployeeID, SUM(HoursWorked) h, SUM(HoursOvertime) o
          FROM dbo.WorkTime WHERE WorkDate BETWEEN @PayPeriod AND @end GROUP BY EmployeeID) w
    JOIN #sal s ON s.EmployeeID = w.EmployeeID
    CROSS APPLY (VALUES (1, CAST(ROUND(s.Salary * w.h / @norm, 2) AS decimal(12,2))),
                        (2, CAST(ROUND(s.Salary * w.o / @norm * 2, 2) AS decimal(12,2)))) x(TypeID, Amount)
    WHERE x.Amount > 0;

    -- 29.7 – середня кількість календарних днів у місяці
    INSERT dbo.Accruals (EmployeeID, PayPeriod, AccrualDate, AccrualTypeID, Amount)
    SELECT v.EmployeeID, @PayPeriod, @end, x.TypeID, CAST(ROUND(SUM(s.Salary / 29.7 * x.Days * t.PayRate), 2) AS decimal(12,2))
    FROM dbo.Vacations v
    JOIN dbo.VacationTypes t ON t.VacationTypeID = v.VacationTypeID AND t.PayRate > 0
    JOIN #sal s ON s.EmployeeID = v.EmployeeID
    CROSS APPLY (SELECT CASE WHEN v.VacationTypeID = 2 THEN 4 ELSE 3 END AS TypeID,
                        DATEDIFF(DAY, IIF(v.StartDate < @PayPeriod, @PayPeriod, v.StartDate),
                                      IIF(v.EndDate > @end, @end, v.EndDate)) + 1 AS Days) x
    WHERE v.StartDate <= @end AND v.EndDate >= @PayPeriod
    GROUP BY v.EmployeeID, x.TypeID;

    INSERT dbo.Deductions (EmployeeID, PayPeriod, DeductionDate, DeductionTypeID, Amount)
    SELECT a.EmployeeID, @PayPeriod, @end, r.DeductionTypeID, CAST(ROUND(a.s * r.Rate, 2) AS decimal(12,2))
    FROM (SELECT EmployeeID, SUM(Amount) s FROM dbo.Accruals WHERE PayPeriod = @PayPeriod GROUP BY EmployeeID) a
    CROSS JOIN (SELECT DeductionTypeID, Rate, ROW_NUMBER() OVER (PARTITION BY DeductionTypeID ORDER BY ValidFrom DESC) rn
                FROM dbo.DeductionRates WHERE ValidFrom <= @end) r
    WHERE r.rn = 1 AND ROUND(a.s * r.Rate, 2) > 0;
    COMMIT;
END;
GO
-- Виплатити залишок за період усьому підрозділу
CREATE OR ALTER PROCEDURE dbo.usp_PayDepartment
    @DepartmentID int, @PayPeriod date, @PaymentDate date, @PaymentMethod nvarchar(30) = N'Банківський переказ'
AS
BEGIN
    SET NOCOUNT, XACT_ABORT ON;
    INSERT dbo.Payments (EmployeeID, PayPeriod, PaymentDate, PaymentKind, PaymentMethod, Amount)
    SELECT f.EmployeeID, @PayPeriod, @PaymentDate, N'Зарплата', @PaymentMethod, f.Debt
    FROM dbo.fn_PayrollByPeriod(@PayPeriod) f JOIN dbo.Employees e ON e.EmployeeID = f.EmployeeID
    WHERE e.DepartmentID = @DepartmentID AND f.Debt > 0;
    SELECT @@ROWCOUNT AS PaidEmployees;
END;
GO
-- Розрахункова відомість підрозділу
CREATE OR ALTER PROCEDURE dbo.usp_DepartmentPayroll @DepartmentID int, @PayPeriod date AS
BEGIN
    SET NOCOUNT ON;
    SELECT e.PersonnelNumber, CONCAT_WS(N' ', e.LastName, e.FirstName, e.MiddleName) AS FullName, p.PositionName,
           f.Accrued, f.Deducted, f.NetPay, f.Paid, f.Debt
    FROM dbo.fn_PayrollByPeriod(@PayPeriod) f
    JOIN dbo.Employees e ON e.EmployeeID = f.EmployeeID
    CROSS APPLY (SELECT TOP (1) h.DepartmentID, h.PositionID FROM dbo.EmployeePositionHistory h
                 WHERE h.EmployeeID = e.EmployeeID AND h.StartDate <= EOMONTH(@PayPeriod) ORDER BY h.StartDate DESC) h
    JOIN dbo.Positions p ON p.PositionID = h.PositionID
    WHERE h.DepartmentID = @DepartmentID
    ORDER BY FullName;
END;
GO
