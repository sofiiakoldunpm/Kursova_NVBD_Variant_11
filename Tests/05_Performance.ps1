# Порівнює швидкість: OLTP, сховище (зірка), таблиця-агрегат, OLAP-куб; вплив індексів і агрегацій.
# Кожен запит: один прогрівальний запуск і п'ять замірів, у таблиці медіана. Запускати без іншого навантаження.
param([string]$Server = '.\KURSOVA', [string]$Csv = (Join-Path $PSScriptRoot 'performance_results.csv'), [switch]$CompareAggregations)
[void][Reflection.Assembly]::LoadWithPartialName('Microsoft.AnalysisServices.AdomdClient')
$res = New-Object Collections.ArrayList
function Median($a) { $s = @($a | Sort-Object); $s[[int][Math]::Floor($s.Count / 2)] }
function Measure-Sql($db, $q) {
    $cn = New-Object Data.SqlClient.SqlConnection "Server=$Server;Database=$db;Integrated Security=true"; $cn.Open()
    $box = @{ n = 0 }; $cn.add_InfoMessage({ param($o, $e) foreach ($m in [regex]::Matches($e.Message, 'logical reads (\d+)')) { $box.n += [int]$m.Groups[1].Value } }.GetNewClosure())
    $c = $cn.CreateCommand(); $c.CommandTimeout = 120; $t = @(); $n = 0
    foreach ($i in 0..5) { $c.CommandText = $q; $w = [Diagnostics.Stopwatch]::StartNew(); $r = $c.ExecuteReader(); $n = 0; while ($r.Read()) { $n++ }; $r.Close(); if ($i) { $t += $w.Elapsed.TotalMilliseconds } }
    $c.CommandText = 'SET STATISTICS IO ON'; [void]$c.ExecuteNonQuery(); $c.CommandText = $q; $r = $c.ExecuteReader(); while ($r.Read()) {}; [void]$r.NextResult(); $r.Close(); $cn.Close()
    , @((Median $t), $box.n, $n)
}
function Measure-Mdx($db, $q, [switch]$Cold) {
    $cn = New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection "Data Source=$Server;Catalog=$db"; $cn.Open(); $t = @(); $n = 0
    foreach ($i in 0..5) {
        $c = $cn.CreateCommand()
        if ($Cold) { $c.CommandText = "<ClearCache xmlns=`"http://schemas.microsoft.com/analysisservices/2003/engine`"><Object><DatabaseID>$db</DatabaseID></Object></ClearCache>"; [void]$c.ExecuteNonQuery() }
        $c.CommandText = $q; $w = [Diagnostics.Stopwatch]::StartNew(); $r = $c.ExecuteReader(); $n = 0; while ($r.Read()) { $n++ }; $r.Close(); if ($i) { $t += $w.Elapsed.TotalMilliseconds }
    }
    $cn.Close(); , @((Median $t), $null, $n)
}
function Add($task, $where, $m) { [void]$res.Add([pscustomobject]@{ Запит = $task; Джерело = $where; мс = [Math]::Round($m[0], 1); Читань = $m[1]; Рядків = $m[2] }) }
$H = 'CROSS APPLY (SELECT TOP (1) h.DepartmentID FROM dbo.EmployeePositionHistory h WHERE h.EmployeeID = {0}.EmployeeID AND h.StartDate <= {1} ORDER BY h.StartDate DESC) h JOIN dbo.Departments d ON d.DepartmentID = h.DepartmentID'

$n = 'Фонд оплати за роками й підрозділами'
Add $n 'OLTP' (Measure-Sql 'Kursova_Payroll' "SELECT YEAR(a.AccrualDate) y, d.DepartmentName, SUM(a.Amount) s FROM dbo.Accruals a $($H -f 'a', 'a.AccrualDate') GROUP BY YEAR(a.AccrualDate), d.DepartmentName")
Add $n 'Сховище, зірка' (Measure-Sql 'Kursova_Payroll_DW' 'SELECT t.[Year], d.DepartmentName, SUM(f.Amount) s FROM dbo.FactPayroll f JOIN dbo.DimDate t ON t.DateKey = f.DateKey JOIN dbo.DimDepartment d ON d.DepartmentKey = f.DepartmentKey WHERE f.EventTypeKey < 20 GROUP BY t.[Year], d.DepartmentName')
Add $n 'Сховище, агрегат' (Measure-Sql 'Kursova_Payroll_DW' 'SELECT f.MonthKey / 100 y, d.DepartmentName, SUM(f.TotalAmount) s FROM dbo.FactDepartmentMonth f JOIN dbo.DimDepartment d ON d.DepartmentKey = f.DepartmentKey WHERE f.EventTypeKey < 20 GROUP BY f.MonthKey / 100, d.DepartmentName')
$m1 = 'SELECT {[Measures].[Нараховано]} ON 0, NON EMPTY [Дата].[Календар].[Рік].MEMBERS * [Підрозділ].[Структура].[Підрозділ].MEMBERS ON 1 FROM [Payroll_Cube]'
Add $n 'Куб, холодний кеш' (Measure-Mdx 'Payroll_Cube' $m1 -Cold); Add $n 'Куб, теплий кеш' (Measure-Mdx 'Payroll_Cube' $m1)

$n = 'Надурочні години за роками й типами підрозділів'
Add $n 'OLTP' (Measure-Sql 'Kursova_Payroll' "SELECT YEAR(w.WorkDate) y, d.DepartmentType, SUM(w.HoursWorked) h1, SUM(w.HoursOvertime) h2 FROM dbo.WorkTime w $($H -f 'w', 'w.WorkDate') GROUP BY YEAR(w.WorkDate), d.DepartmentType")
Add $n 'Сховище, зірка' (Measure-Sql 'Kursova_Payroll_DW' 'SELECT t.[Year], d.DepartmentType, SUM(f.HoursWorked) h1, SUM(f.HoursOvertime) h2 FROM dbo.FactWorkTime f JOIN dbo.DimDate t ON t.DateKey = f.DateKey JOIN dbo.DimDepartment d ON d.DepartmentKey = f.DepartmentKey GROUP BY t.[Year], d.DepartmentType')
$m2 = 'SELECT {[Measures].[Відпрацьовано годин], [Measures].[Надурочні години]} ON 0, NON EMPTY [Дата].[Календар].[Рік].MEMBERS * [Підрозділ].[Структура].[Тип підрозділу].MEMBERS ON 1 FROM [Payroll_Cube]'
Add $n 'Куб, холодний кеш' (Measure-Mdx 'Payroll_Cube' $m2 -Cold); Add $n 'Куб, теплий кеш' (Measure-Mdx 'Payroll_Cube' $m2)

$n = 'Борг наростаючим підсумком за місяцями'
Add $n 'OLTP' (Measure-Sql 'Kursova_Payroll' 'SELECT m, SUM(SUM(s)) OVER (ORDER BY m) debt FROM (SELECT EOMONTH(AccrualDate) m, Amount s FROM dbo.Accruals UNION ALL SELECT EOMONTH(DeductionDate), -Amount FROM dbo.Deductions UNION ALL SELECT EOMONTH(PaymentDate), -Amount FROM dbo.Payments) x GROUP BY m')
Add $n 'Сховище, зірка' (Measure-Sql 'Kursova_Payroll_DW' 'SELECT t.MonthKey, SUM(SUM(IIF(f.EventTypeKey < 20, f.Amount, -f.Amount))) OVER (ORDER BY t.MonthKey) debt FROM dbo.FactPayroll f JOIN dbo.DimDate t ON t.DateKey = f.DateKey GROUP BY t.MonthKey')
$m3 = 'SELECT {[Measures].[Борг на кінець періоду]} ON 0, [Дата].[Календар].[Місяць].MEMBERS ON 1 FROM [Payroll_Cube]'
Add $n 'Куб, холодний кеш' (Measure-Mdx 'Payroll_Cube' $m3 -Cold); Add $n 'Куб, теплий кеш' (Measure-Mdx 'Payroll_Cube' $m3)

$n = 'Індекс: нарахування за один місяць'
$q = "SELECT EmployeeID, SUM(Amount) s FROM dbo.Accruals {0} WHERE PayPeriod = '2025-06-01' GROUP BY EmployeeID"
Add $n 'без індексу (повний перегляд)' (Measure-Sql 'Kursova_Payroll' ($q -f 'WITH (INDEX(1), FORCESCAN)')); Add $n 'з індексом IX_Accruals_Period' (Measure-Sql 'Kursova_Payroll' ($q -f ''))
$n = 'Секції: години за один рік'
Add $n 'фільтр через функцію, усі секції' (Measure-Sql 'Kursova_Payroll_DW' 'SELECT DepartmentKey, SUM(HoursWorked) h FROM dbo.FactWorkTime WHERE DateKey / 10000 = 2025 GROUP BY DepartmentKey')
Add $n 'фільтр за ключем, одна секція' (Measure-Sql 'Kursova_Payroll_DW' 'SELECT DepartmentKey, SUM(HoursWorked) h FROM dbo.FactWorkTime WHERE DateKey >= 20250101 AND DateKey < 20260101 GROUP BY DepartmentKey')
if ($CompareAggregations) {
    # тимчасова копія куба без агрегацій; після заміру видаляється
    [void][Reflection.Assembly]::LoadWithPartialName('Microsoft.AnalysisServices'); $NoAggDb = 'Payroll_Cube_NoAgg_Test'
    $s = New-Object Microsoft.AnalysisServices.Server; $s.Connect("Data Source=$Server"); $b = Join-Path $s.ServerProperties['BackupDir'].Value 'Payroll_Cube_v2.abf'
    $s.Databases.FindByName('Payroll_Cube').Backup($b, $true); $s.Restore($b, $NoAggDb, $true); $s.Refresh($true); $db = $s.Databases.FindByName($NoAggDb)
    foreach ($mg in $db.Cubes[0].MeasureGroups) { foreach ($p in $mg.Partitions) { $p.AggregationDesignID = $null }; $mg.Update('ExpandFull') }
    $db.Process('ProcessFull')
    foreach ($x in @('Агрегації куба: фонд за роками й підрозділами', $m1), @('Агрегації куба: години за роками й типами', $m2)) {
        Add $x[0] 'без агрегацій, холодний кеш' (Measure-Mdx $NoAggDb $x[1] -Cold); Add $x[0] 'з агрегаціями, холодний кеш' (Measure-Mdx 'Payroll_Cube' $x[1] -Cold)
    }
    $db.Drop(); $s.Disconnect()
}
$res | Format-Table -AutoSize | Out-String -Width 170
$res | Export-Csv $Csv -NoTypeInformation -Encoding UTF8
