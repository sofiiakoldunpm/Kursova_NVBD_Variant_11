# Формує CSV-файли терміналів обліку часу за грудень 2026 року для пакета Import_Timesheets.
# У файли навмисно додано ~1 % «брудних» рядків: дублікати, порожні та помилкові значення, різні формати.
param([string]$Server = '.\KURSOVA')
$out = Join-Path $PSScriptRoot '..\SSIS_Projects\Payroll_ETL\Input'
New-Item -ItemType Directory -Force $out | Out-Null
$sql = @"
SELECT e.PersonnelNumber, c.CalendarDate, d.DepartmentType
FROM Kursova_Payroll.dbo.Employees e JOIN Kursova_Payroll.dbo.Departments d ON d.DepartmentID = e.DepartmentID
CROSS JOIN Kursova_Payroll.dbo.WorkCalendar c
WHERE e.DismissalDate IS NULL AND c.IsWorkingDay = 1 AND c.CalendarDate BETWEEN '2026-12-01' AND '2026-12-25'
ORDER BY c.CalendarDate, e.EmployeeID
"@
$cn = New-Object Data.SqlClient.SqlConnection "Server=$Server;Integrated Security=true"; $cn.Open()
$cmd = $cn.CreateCommand(); $cmd.CommandText = $sql; $r = $cmd.ExecuteReader()
$rnd = New-Object Random 11
$files = @{}
foreach ($k in '01', '02', '03') { $files[$k] = New-Object Text.StringBuilder; [void]$files[$k].Append("PersonnelNumber;WorkDate;HoursWorked;HoursOvertime`r`n") }
while ($r.Read()) {
    $no = $r.GetString(0); $d = $r.GetDateTime(1); $prod = $r.GetString(2) -eq 'Виробництво'
    $f = if ($d.Day -le 10) { '01' } elseif ($d.Day -le 20) { '02' } else { '03' }
    $h = if ($rnd.Next(100) -lt 94) { '8' } else { [string]$rnd.Next(4, 8) }
    $o = if ($h -eq '8' -and $rnd.Next(1000) -lt $(if ($prod) { 100 } else { 20 })) { [string]$rnd.Next(1, 4) } else { '0' }
    # файл 02 має інший формат дат і чисел
    $ds = if ($f -eq '02') { $d.ToString('dd.MM.yyyy') } else { $d.ToString('yyyy-MM-dd') }
    if ($f -eq '02') { $h = "$h,0" }
    switch ($rnd.Next(1000)) {
        0 { $h = '' } 1 { $h = '25' } 2 { $h = 'н/д' } 3 { $no = '9999999' } 4 { $ds = '2026-13-45' } 5 { $o = '' }
        6 { $no = "  $($no.TrimStart('0')) " }
        { $_ -in 7, 8, 9 } { [void]$files[$f].Append("$no;$ds;$h;$o`r`n") }   # повний дублікат
    }
    [void]$files[$f].Append("$no;$ds;$h;$o`r`n")
}
$r.Close(); $cn.Close()
foreach ($k in $files.Keys) { [IO.File]::WriteAllText((Join-Path $out "timesheet_2026-12_$k.csv"), $files[$k].ToString(), (New-Object Text.UTF8Encoding $false)) }
Get-ChildItem $out -Filter *.csv | Select-Object Name, Length
