/* 10 500 працівників: 1 800 працювали до початку обліку (01.01.2016), решту прийнято у 2016–2026.
   Тривалість роботи має експоненційний розподіл, тому частину працівників звільнено. */
USE Kursova_Payroll;
GO
SET NOCOUNT ON;
DECLARE @dataEnd date = '2026-11-30';
CREATE TABLE #ln (i int IDENTITY(0,1), v nvarchar(60));
CREATE TABLE #fn (g char(1), i int, v nvarchar(60));
CREATE TABLE #mn (g char(1), i int, v nvarchar(60));
INSERT #ln (v) SELECT value FROM STRING_SPLIT(N'Шевченко,Коваленко,Бондаренко,Ткаченко,Кравченко,Олійник,Шевчук,Поліщук,Бондар,Ткачук,Мороз,Марченко,Лисенко,Руденко,Савченко,Петренко,Кравчук,Клименко,Павленко,Савчук,Кузьменко,Левченко,Пономаренко,Василенко,Карпенко,Гончаренко,Мельничук,Гаврилюк,Харченко,Мельник,Романюк,Коваль,Кучеренко,Сидоренко,Яценко,Литвиненко,Назаренко,Костенко,Панченко,Семенюк,Вовк,Гнатюк,Захарчук,Іванюк,Дмитренко,Федоренко,Тимошенко,Юрченко,Приходько,Гриценко,Костюк,Швець,Собко,Радченко,Мартинюк,Бойко,Кириленко,Остапчук,Процюк,Стеценко,Дячук,Нестеренко,Гайдук,Кушнір', N',');
INSERT #fn SELECT 'M', ROW_NUMBER() OVER (ORDER BY value) - 1, value FROM STRING_SPLIT(N'Олександр,Андрій,Сергій,Володимир,Іван,Микола,Василь,Юрій,Віктор,Олег,Дмитро,Максим,Роман,Богдан,Тарас,Ігор,Петро,Ярослав,Михайло,Артем,Назар,Павло,Остап,Євген', N',');
INSERT #fn SELECT 'F', ROW_NUMBER() OVER (ORDER BY value) - 1, value FROM STRING_SPLIT(N'Олена,Наталія,Ірина,Оксана,Тетяна,Марія,Ганна,Юлія,Катерина,Світлана,Людмила,Анастасія,Вікторія,Софія,Христина,Галина,Леся,Надія,Любов,Дарина,Соломія,Зоряна,Аліна,Інна', N',');
INSERT #mn SELECT 'M', ROW_NUMBER() OVER (ORDER BY value) - 1, value FROM STRING_SPLIT(N'Олександрович,Андрійович,Сергійович,Володимирович,Іванович,Миколайович,Васильович,Юрійович,Вікторович,Олегович,Дмитрович,Романович,Богданович,Ігорович,Петрович,Ярославович,Михайлович,Павлович', N',');
INSERT #mn SELECT 'F', ROW_NUMBER() OVER (ORDER BY value) - 1, value FROM STRING_SPLIT(N'Олександрівна,Андріївна,Сергіївна,Володимирівна,Іванівна,Миколаївна,Василівна,Юріївна,Вікторівна,Олегівна,Дмитрівна,Романівна,Богданівна,Ігорівна,Петрівна,Ярославівна,Михайлівна,Павлівна', N',');

-- кумулятивні ваги для вибору підрозділу й посади
SELECT d.DepartmentID, g.Grp,
       1.0 * (SUM(g.W) OVER (ORDER BY d.DepartmentID) - g.W) / SUM(g.W) OVER () AS lo,
       1.0 *  SUM(g.W) OVER (ORDER BY d.DepartmentID)        / SUM(g.W) OVER () AS hi
INTO #dep FROM gen.Dept g JOIN dbo.Departments d ON d.DepartmentName = g.DepartmentName;
SELECT Grp, PositionID,
       1.0 * (SUM(W) OVER (PARTITION BY Grp ORDER BY Ord) - W) / SUM(W) OVER (PARTITION BY Grp) AS lo,
       1.0 *  SUM(W) OVER (PARTITION BY Grp ORDER BY Ord)      / SUM(W) OVER (PARTITION BY Grp) AS hi
INTO #pos FROM gen.Pos;

SELECT n, IIF(CAST(SUBSTRING(h1,1,4) AS bigint) % 100 < 55, 'M', 'F') AS g,
       CAST(SUBSTRING(h1, 5,4) AS bigint) AS a1, CAST(SUBSTRING(h1, 9,4) AS bigint) AS a2, CAST(SUBSTRING(h1,13,4) AS bigint) AS a3,
       CAST(SUBSTRING(h2, 1,4) AS bigint) / 4294967296.0 AS u1, CAST(SUBSTRING(h2, 5,4) AS bigint) / 4294967296.0 AS u2,
       CAST(SUBSTRING(h2, 9,4) AS bigint) / 4294967296.0 AS u3, CAST(SUBSTRING(h2,13,4) AS bigint) / 4294967296.0 AS u4,
       CAST(SUBSTRING(h3, 1,4) AS bigint) / 4294967296.0 AS u5
INTO #e
FROM (SELECT n, HASHBYTES('MD5', CONCAT('empA', n)) h1, HASHBYTES('MD5', CONCAT('empB', n)) h2, HASHBYTES('MD5', CONCAT('empC', n)) h3
      FROM (SELECT TOP (10500) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) n FROM sys.all_columns a CROSS JOIN sys.all_columns b) q) z;

SELECT e.*, w.HireDate, ROW_NUMBER() OVER (ORDER BY w.HireDate, e.n) AS rn
INTO #h FROM #e e
CROSS APPLY (SELECT IIF(e.n <= 1800, DATEADD(DAY, CAST(e.u1 * 2150 AS int), CAST('2010-01-11' AS date)),
                                     DATEADD(DAY, CAST(e.u1 * 3965 AS int), CAST('2016-01-05' AS date))) AS raw) r
CROSS APPLY (SELECT MIN(CalendarDate) AS HireDate FROM dbo.WorkCalendar WHERE CalendarDate BETWEEN r.raw AND DATEADD(DAY, 10, r.raw) AND IsWorkingDay = 1) w;

INSERT dbo.Employees (PersonnelNumber, LastName, FirstName, MiddleName, BirthDate, HireDate, DismissalDate, DepartmentID, PositionID)
SELECT RIGHT(CONCAT('0000000', h.rn), 7), l.v, f.v, m.v,
       DATEADD(DAY, -CAST(18 * 365.25 + 10 + POWER(h.u4, 1.3) * 38 * 365.25 AS int), h.HireDate),
       h.HireDate, IIF(t.dis < @dataEnd, t.dis, NULL), d.DepartmentID, p.PositionID
FROM #h h
JOIN #ln l ON l.i = h.a1 % (SELECT COUNT(*) FROM #ln)
JOIN #fn f ON f.g = h.g AND f.i = h.a2 % 24
JOIN #mn m ON m.g = h.g AND m.i = h.a3 % 18
JOIN #dep d ON h.u2 >= d.lo AND h.u2 < d.hi
JOIN #pos p ON p.Grp = d.Grp AND h.u3 >= p.lo AND h.u3 < p.hi
CROSS APPLY (SELECT DATEADD(DAY, 60 + CAST(-LOG(1 - h.u5) * 700 AS int), IIF(h.HireDate < '2016-01-01', CAST('2016-01-01' AS date), h.HireDate)) AS dis) t
ORDER BY h.rn;
PRINT CONCAT('Employees: ', @@ROWCOUNT);
GO
