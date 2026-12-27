# Публікує спільні джерела даних і звіти варіанта 11 на сервер звітів.
param([string]$Url = 'http://localhost/ReportServer', [string]$Folder = '/Payroll_Reports', [string[]]$Only)
$ErrorActionPreference = 'Stop'
$dir = Join-Path $PSScriptRoot 'Payroll_Reports'
$rs = New-WebServiceProxy -Uri "$Url/ReportService2010.asmx?wsdl" -UseDefaultCredential
$ns = $rs.GetType().Namespace
foreach ($f in 'Data Sources', $Folder.Trim('/')) { if ($rs.GetItemType("/$f") -eq 'Unknown') { [void]$rs.CreateFolder($f, '/', $null) } }
# наявні джерела не перезаписуються
foreach ($file in Get-ChildItem "$dir\*.rds") {
    [xml]$x = Get-Content $file.FullName -Encoding UTF8; $n = $x.RptDataSource.Name
    if ($rs.GetItemType("/Data Sources/$n") -eq 'DataSource') { continue }
    $d = New-Object "$ns.DataSourceDefinition"
    $d.Extension = $x.RptDataSource.ConnectionProperties.Extension
    $d.ConnectString = $x.RptDataSource.ConnectionProperties.ConnectString
    $d.CredentialRetrieval = 'Integrated'; $d.Enabled = $true; $d.EnabledSpecified = $true
    [void]$rs.CreateDataSource($n, '/Data Sources', $false, $d, $null); "джерело $n"
}
$names = 'Employee_Payments_Sub', 'Debt_Employees', 'Payroll_Statement', 'Payment_List', 'Employee_Work', 'Company_Debt', 'Payroll_Fund_Analysis', 'Dashboard',
    'Payroll_By_Department', 'Payroll_By_Month', 'Payroll_By_Position', 'Payroll_Charts', 'Payroll_Fund_Matrix', 'WorkTime_By_Department'
$fail = 0
foreach ($n in $names) {
    if ($Only -and $Only -notcontains $n) { continue }
    $t = [IO.File]::ReadAllText("$dir\$n.rdl") -replace '<DataSourceReference>(?!/)', '<DataSourceReference>/Data Sources/'
    $w = $null
    try { [void]$rs.CreateCatalogItem('Report', $n, $Folder, $true, [Text.Encoding]::UTF8.GetBytes($t), $null, [ref]$w); "звіт $n" } catch { $fail++; "ПОМИЛКА $n : $($_.Exception.Message)" }
    foreach ($m in $w) { "   $($m.Severity): $($m.Message)" }
}
if ($fail) { exit 1 }
