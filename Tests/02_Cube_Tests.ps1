# Виконує демонстраційні MDX-запити й звіряє куб зі сховищем
param([string]$Server = '.\KURSOVA')
[void][Reflection.Assembly]::LoadWithPartialName('Microsoft.AnalysisServices.AdomdClient')
$cn = New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection "Data Source=$Server;Catalog=Payroll_Cube"; $cn.Open()
function Invoke-Mdx($q) {
    $c = $cn.CreateCommand(); $c.CommandText = $q
    $cs = $c.ExecuteCellSet(); $cols = $cs.Axes[0].Set.Tuples; $i = 0
    if ($cs.Axes.Count -lt 2) { return (0..($cols.Count - 1) | ForEach-Object { $cs.Cells[$_].Value }) }
    ' | ' + (($cols | ForEach-Object { ($_.Members | ForEach-Object Caption) -join '/' }) -join ' | ')
    foreach ($t in $cs.Axes[1].Set.Tuples) { $row = for ($j = 0; $j -lt $cols.Count; $j++) { $cs.Cells[$j, $i].FormattedValue }; (($t.Members | ForEach-Object Caption) -join '/') + ' | ' + ($row -join ' | '); $i++ }
}
$text = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\SSAS_Projects\MDX\Demo_Queries.mdx'))
foreach ($q in ($text -split ';\s*(?=\r?\n)' | Where-Object { $_ -match 'SELECT' })) { ''; ($q -split "`n" | Where-Object { $_ -match '^--' }); $w = [Diagnostics.Stopwatch]::StartNew(); Invoke-Mdx ($q.Substring($q.IndexOf('SELECT'))); "[$($w.ElapsedMilliseconds) мс]" }
''; '-- Звірка куба зі сховищем'
$a = Invoke-Mdx 'SELECT {[Measures].[Нараховано],[Measures].[Утримано],[Measures].[Виплачено],[Measures].[Відпрацьовано годин],[Measures].[Надурочні години],[Measures].[Людино-дні],[Measures].[Кількість працівників],[Measures].[Мінімальне нарахування],[Measures].[Максимальне нарахування]} ON 0 FROM [Payroll_Cube]'
$sc = New-Object Data.SqlClient.SqlConnection "Server=$Server;Database=Kursova_Payroll_DW;Integrated Security=true"; $sc.Open(); $c = $sc.CreateCommand()
$c.CommandText = 'SELECT SUM(IIF(EventTypeKey<20,Amount,0)),SUM(IIF(EventTypeKey BETWEEN 21 AND 29,Amount,0)),SUM(IIF(EventTypeKey>30,Amount,0)),(SELECT SUM(HoursWorked) FROM FactWorkTime),(SELECT SUM(HoursOvertime) FROM FactWorkTime),(SELECT COUNT(*) FROM FactWorkTime),COUNT(DISTINCT EmployeeID),MIN(IIF(EventTypeKey<20,Amount,NULL)),MAX(IIF(EventTypeKey<20,Amount,NULL)) FROM FactPayroll'
$rd = $c.ExecuteReader(); [void]$rd.Read(); $bad = 0
foreach ($k in 0..8) { $ok = [Math]::Abs([decimal]$a[$k] - [decimal]$rd.GetValue($k)) -lt 0.01; if (-not $ok) { $bad++ }; "{0,-26}{1,22}{2,22}  {3}" -f ('Нараховано','Утримано','Виплачено','Години','Надурочні','Людино-дні','Працівники','Мінімум','Максимум')[$k], $a[$k], $rd.GetValue($k), $(if ($ok) { 'OK' } else { 'FAIL' }) }
$rd.Close(); $sc.Close(); $cn.Close(); if ($bad) { exit 1 }