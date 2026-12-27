# Перевіряє рендеринг звітів із різними параметрами та експорт у PDF, Excel, Word.
param([string]$Url = 'http://localhost/ReportServer', [string]$Folder = '/Payroll_Reports', [string]$Out = (Join-Path $env:TEMP 'payroll_report_tests'))
New-Item -ItemType Directory -Force $Out | Out-Null
function P($s) { [uri]::EscapeDataString($s) }
$y25 = P '[Дата].[Календар].[Рік].&[2025]'; $y24 = P '[Дата].[Календар].[Рік].&[2024]'; $m = P '[Дата].[Календар].[Місяць].&[202611]'; $pr = P '[Підрозділ].[Тип підрозділу].&[Виробництво]'
$tests = @(
    @('Розрахункова відомість: типові параметри', 'Payroll_Statement', '', 'PDF', $true),
    @('Розрахункова відомість: офіс, бухгалтерія, 01.2026', 'Payroll_Statement', "&DeptType=$(P 'Офіс')&Dept=2&Period=2026-01-01", 'PDF', $true),
    @('Розрахункова відомість: лише надурочні', 'Payroll_Statement', '&OnlyOvertime=true', 'EXCELOPENXML', $true),
    @('Відомість на отримання: аванс, два підрозділи, готівка', 'Payment_List', "&Kind=$(P 'Аванс')&Depts=1&Depts=2&Methods=$(P 'Готівка')", 'PDF', $true),
    @('Відомість на отримання: усі підрозділи', 'Payment_List', '', 'WORDOPENXML', $true),
    @('Робота працівника: діапазон дат', 'Employee_Work', '&DateFrom=2026-03-01&DateTo=2026-05-31', 'PDF', $true),
    @('Борг: листопад 2026, лише виробництво', 'Company_Debt', "&Month=$m&Types=$pr", 'PDF', $true),
    @('Борг працівників: деталізація, від 5000 грн', 'Debt_Employees', '&DeptKey=1&MonthKey=202611&MinDebt=5000', 'PDF', $true),
    @('Аналіз фонду: 2024–2025, квартали', 'Payroll_Fund_Analysis', "&Years=$y24&Years=$y25&ShowQuarters=true", 'EXCELOPENXML', $true),
    @('Дашборд: 2025 рік', 'Dashboard', "&Year=$y25", 'PDF', $true),
    @('Неправильна дата відхиляється', 'Employee_Work', '&DateFrom=abc', 'PDF', 'rsReportParameterTypeMismatch'),
    @('Невідомий підрозділ відхиляється', 'Payroll_Statement', "&DeptType=$(P 'Офіс')&Dept=999", 'PDF', 'rsInvalidReportParameter'))
# повільні негативні перевірки починаються першими
$jobs = $tests | Sort-Object { $_[4] -is [bool] } | ForEach-Object -Begin { $i = 0 } -Process {
    while (@(Get-Job -State Running).Count -ge 4) { Start-Sleep -Milliseconds 200 }
    $i++; Start-Job -ArgumentList $_[0], "$Url`?$Folder/$($_[1])&rs:Command=Render&rs:Format=$($_[3])$($_[2])", $_[4], "$Out\$i.bin" -ScriptBlock {
        param($name, $u, $expect, $file)
        $code = ''
        $w = [Diagnostics.Stopwatch]::StartNew(); $ok = $false
        try { $r = Invoke-WebRequest $u -UseDefaultCredentials -UseBasicParsing -OutFile $file -PassThru -TimeoutSec 90; $ok = $r.Headers['Content-Type'] -notmatch 'text/html' } catch { try { $st = $_.Exception.Response.GetResponseStream(); if ($st.CanSeek) { $st.Position = 0 }; $b = (New-Object IO.StreamReader $st).ReadToEnd(); $code = [regex]::Matches($b, 'rs[A-Z]\w+') | ForEach-Object Value } catch { $code = 'немає відповіді' } }
        [pscustomobject]@{ Тест = $name; Очікувано = $(if ($expect -is [bool]) { 'звіт' } else { 'відмова' }); Результат = $(if (($expect -is [bool] -and $ok) -or ($expect -is [string] -and -not $ok -and $code -contains $expect)) { 'OK' } else { 'FAIL' }); мс = $w.ElapsedMilliseconds; КБ = $(if ($ok) { [int]((Get-Item $file).Length / 1KB) }) }
    }
}
$res = $jobs | Wait-Job | Receive-Job | Select-Object Тест, Очікувано, Результат, мс, КБ; $jobs | Remove-Job
$res | Format-Table -AutoSize | Out-String -Width 160
$bad = @($res | Where-Object Результат -ne 'OK').Count; "Пройдено: $($res.Count - $bad) із $($res.Count)"
if ($bad) { exit 1 }
