# Курсова робота «Надвеликі бази даних». Варіант 11: Оплата праці

Система обліку та аналізу оплати праці на платформі Microsoft SQL Server 2022: облікова база, сховище даних, пакети SSIS, багатовимірний куб SSAS і звіти SSRS.

**Виконавець:** Колдун Софія Юріївна, ПМ-43 · **Репозиторій:** [GitHub](https://github.com/sofiiakoldunpm/Kursova_NVBD_Variant_11) · **Відео:** _посилання на YouTube_ · **Записка:** [Documentation](Documentation/)

![Інформаційна панель](Documentation/screenshots/Dashboard.png)

## Архітектура

![Архітектура системи](Documentation/diagrams/architecture.png)

| Рівень | Технологія | Зміст |
|---|---|---|
| Облікова база `Kursova_Payroll` | SQL Server | 15 таблиць, 3НФ, 5,96 млн рядків, 22 CHECK, 15 FK, 5 тригерів |
| ETL `Payroll_ETL` | SSIS | 2 пакети, 9 типів перетворень, інкремент, SCD 1 і 2, журнал, звірка сум |
| Сховище `Kursova_Payroll_DW` | SQL Server | зірка: 5 вимірів, 3 таблиці фактів, columnstore, секції за роками |
| Куб `Payroll_Cube` | SSAS | 3 групи мір, 12 обчислюваних мір, 3 KPI, 36 секцій, агрегації, 2 перспективи |
| Звіти `Payroll_Reports` | SSRS | 5 звітів варіанта, інформаційна панель, деталізація, вкладений звіт |

Усі прізвища та суми синтетичні.

## Обсяг даних

| Таблиця | Рядків | Вимога |
|---|---:|---:|
| Працівники | 10 500 | 10 000 |
| Облік робочого часу | 4 421 261 | 1 000 000 |
| Нарахування, утримання, виплати | 1 438 269 | – |
| Період | 01.2016 – 11.2026 | 10 років |

Грудень 2026 року навмисно не завантажено: на ньому демонструється інкрементальне завантаження.

## Структура репозиторію

```
Database/         створення бази, обмеження, індекси, тригери, процедури
DataGeneration/   генерація, перевірка та резервна копія даних
DataWarehouse/    сховище та службові процедури ETL
SSIS_Projects/    пакети Import_Timesheets і Load_DW, вхідні CSV
SSAS_Projects/    куб Payroll_Cube, обчислення та приклади MDX, обробка куба
SSRS_Projects/    звіти та скрипт публікації
Tests/            тести цілісності, куба, звітів; заміри продуктивності
Documentation/    записка, діаграми, знімки звітів
Run_All.ps1       створення та наповнення облікової бази
```

## Вимоги

- SQL Server 2022 (Database Engine, Integration Services, Analysis Services у багатовимірному режимі, Reporting Services);
- Visual Studio 2022 з розширеннями Integration Services, Analysis Services і Reporting Services;
- `sqlcmd`, Windows PowerShell 5.1, близько 5 ГБ на диску.

Екземпляр за замовчуванням `.\KURSOVA`. Інший екземпляр потрібно вказати параметром `-Server` у скриптах, у з'єднаннях пакетів SSIS, файлі `.ds` куба та файлах `.rds` звітів. Пакети й вхідна тека очікують проєкт за адресою `D:\Kursova_NVBD_Variant_11`; для іншого розташування змініть змінну `InputFolder` пакета `Import_Timesheets`.

## Порядок запуску

Команди виконуються в теці проєкту. Наявні бази скрипти не видаляють.

1. **Облікова база** (близько 11 хвилин):
   ```powershell
   .\Run_All.ps1 -Server .\KURSOVA
   ```
2. **Сховище та процедури ETL:**
   ```powershell
   '01_CREATE_DW','02_ETL_PROCEDURES','03_GRANT_SSAS' | ForEach-Object { sqlcmd -S .\KURSOVA -E -C -I -b -f 65001 -i "DataWarehouse\$_.sql" }
   ```
3. **Перше завантаження сховища** (близько 2,5 хвилини). Відкрити `SSIS_Projects\Payroll_ETL\Payroll_ETL.sln` і запустити `Load_DW` або виконати:
   ```powershell
   & "C:\Program Files\Microsoft SQL Server\160\DTS\Binn\DTExec.exe" /F "SSIS_Projects\Payroll_ETL\Load_DW.dtsx"
   ```
4. **Куб:** відкрити `SSAS_Projects\Payroll_Cube\Payroll_Cube.sln`, вибрати Deploy, потім обробити (близько 15 секунд):
   ```powershell
   .\SSAS_Projects\Process_Cube.ps1
   ```
5. **Звіти:**
   ```powershell
   .\SSRS_Projects\Deploy_Reports.ps1
   ```
   Адреса звітів: `http://localhost/ReportServer`, тека `Payroll_Reports`.

## Демонстрація інкрементального завантаження

1. Запустити `Import_Timesheets`: 30 227 рядків завантажено, 155 відхилено з причиною.
2. Запустити `Load_DW`: сховище доповнюється лише новими рядками за кілька секунд.
3. Переглянути журнал: `SELECT * FROM Kursova_Payroll_DW.etl.PackageRun` та `etl.RejectedRows`.
4. Повернути стан на 30.11.2026 скриптом `Tests\03_Reset_Demo.sql`.

## Діаграми

| Логічна модель | Схема сховища |
|---|---|
| ![ER](Documentation/diagrams/er_logical.png) | ![Зірка](Documentation/diagrams/dw_star.png) |

| Потік керування Load_DW | Архітектура куба |
|---|---|
| ![ETL](Documentation/diagrams/etl_control.png) | ![Куб](Documentation/diagrams/cube.png) |

## Звіти

| Розрахункова відомість | Аналіз фонду оплати праці |
|---|---|
| ![Відомість](Documentation/screenshots/Payroll_Statement.png) | ![Фонд](Documentation/screenshots/Payroll_Fund_Analysis.png) |

| Борг перед працівниками | Робота працівника |
|---|---|
| ![Борг](Documentation/screenshots/Company_Debt.png) | ![Працівник](Documentation/screenshots/Employee_Work.png) |

## Продуктивність

![Продуктивність](Documentation/diagrams/performance.png)

Медіана п'яти запусків, мс:

| Запит | OLTP | Сховище | Куб, холодний кеш | Куб, теплий кеш |
|---|---:|---:|---:|---:|
| Фонд за роками й підрозділами | 461,9 | 23,3 | 36,1 | 6,3 |
| Надурочні за роками й типами | 4 033,5 | 41,2 | 9,5 | 4,1 |
| Борг наростаючим підсумком | 63,0 | 52,3 | 20,4 | 5,5 |

## Тести

| Скрипт | Перевірка | Результат |
|---|---|---|
| `Tests\01_Integrity_Tests.sql` | обмеження, тригери, процедури | 18 із 18 |
| `Tests\02_Cube_Tests.ps1` | міри куба проти SQL | 9 із 9 |
| `Tests\04_Report_Tests.ps1` | параметри та експорт звітів | 12 із 12 |
| `Tests\05_Performance.ps1` | OLTP, сховище, куб | таблиця вище |

## Обмеження моделі

- Календар не враховує Великодня, Трійці та перенесених робочих днів.
- Лікарняні повністю оплачує підприємство.
- Інкрементальне завантаження помічає нові рядки, але не зміни вже перенесених.
