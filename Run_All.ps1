# Створює та наповнює базу Kursova_Payroll з нуля. Наявну базу не видаляє: зупиниться з помилкою.
# Приклад: .\Run_All.ps1 -Server .\KURSOVA
param([string]$Server = '.\KURSOVA')
$steps = 'Database\CREATE_DATABASE', 'Database\CREATE_TABLES', 'Database\CREATE_CONSTRAINTS',
         'DataGeneration\01_References', 'DataGeneration\02_Employees', 'DataGeneration\03_PositionHistory',
         'DataGeneration\04_Vacations', 'DataGeneration\05_WorkTime', 'Database\CREATE_INDEXES',
         'Database\CREATE_PROCEDURES', 'DataGeneration\06_Payroll', 'Database\CREATE_TRIGGERS',
         'DataGeneration\07_Verify', 'DataGeneration\08_Backup'
foreach ($s in $steps) {
    $t = Get-Date
    "=== $s"
    sqlcmd -S $Server -E -C -I -b -W -s '|' -f 65001 -i (Join-Path $PSScriptRoot "$s.sql")
    if ($LASTEXITCODE -ne 0) { "FAILED: $s"; exit 1 }
    "    {0:n1} s" -f ((Get-Date) - $t).TotalSeconds
}
'ALL DONE'
