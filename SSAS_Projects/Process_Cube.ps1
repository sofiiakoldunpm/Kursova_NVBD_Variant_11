# Повна обробка бази Payroll_Cube (виміри, потім куб). Запускати після пакета Load_DW.
param([string]$Server = '.\KURSOVA', [int]$MaxParallel = 2)
[void][Reflection.Assembly]::LoadWithPartialName('Microsoft.AnalysisServices')
$s = New-Object Microsoft.AnalysisServices.Server
$s.Connect("Data Source=$Server")
$xmla = @"
<Batch xmlns="http://schemas.microsoft.com/analysisservices/2003/engine">
  <Parallel MaxParallel="$MaxParallel">
    <Process><Object><DatabaseID>Payroll_Cube</DatabaseID></Object><Type>ProcessFull</Type></Process>
  </Parallel>
</Batch>
"@
$t = Get-Date
$ok = $true
foreach ($r in $s.Execute($xmla)) { foreach ($m in $r.Messages) { $m.Description; if ($m -is [Microsoft.AnalysisServices.XmlaError]) { $ok = $false } } }
$db = $s.Databases.FindByName('Payroll_Cube'); $db.Refresh()
"Стан куба: $($db.Cubes[0].State); час обробки: {0:n0} с" -f ((Get-Date) - $t).TotalSeconds
$s.Disconnect()
if (-not $ok) { exit 1 }