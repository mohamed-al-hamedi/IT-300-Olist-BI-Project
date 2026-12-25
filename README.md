# Olist Data Warehouse and BI (IT-300)

Pipeline: CSV -> Olist_Staging -> SSIS -> Olist_DW -> Power BI

## Folders (submission structure)

| Folder | Content |
|---|---|
| data_raw | The 9 original Olist CSV files |
| dw_design | Star schema diagram, SQL scripts 01-13, data dictionary (PDF and Excel), measure definitions |
| etl | SSIS solution (9 packages), ETL report (docx and PDF), exported dimension and fact CSV files |
| dashboard | Power BI file (3 pages, 11 DAX measures), DAX measures list |
| report | Use case proposal, insights report |
| presentation | Final slides (10 slides, speaker notes included) |
| reference | Project description and the teacher's pipeline drawing (not part of the submission) |

## Run order

1. `dw_design/scripts`: 01 staging, 02 load CSVs (folder `C:\olist_data`), 03 profiling, 04 dimensions, 08 fact table (creates `Fact_Sales`), 11 SSIS support, 12 reconciliation view.
2. Open `etl/SSIS/Olist All Dimensions SSIS.slnx` in Visual Studio and run `Master.dtsx` (see `etl/SSIS/README.md`).
3. Run `09_validation.sql` and `12_etl_reconciliation.sql`, then `13_backup_olist_dw.sql` for the `.bak`.
4. Open the `.pbix`, refresh from `Olist_DW`.

`05` is the Geography source query pasted into SSIS; `06`, `07` and `08` are T-SQL versions of the loads used as a cross-check; `10` holds the KPI and question queries.

## To finish before submitting (needs your machine)

- Run the three new packages once (`Load_Staging`, `Load_Fact_Sales`, `Master`) and take the screenshots for `etl/ETL_Report.docx` (4 control-flow/data-flow shots and the validation shot), then export it to PDF again (2 pages).
- Create the `.bak` with script 13 and put it in `etl`.
- Open the `.pbix` in Power BI Desktop, check the 3 pages, then File > Export > PDF into `dashboard`.
- Add screenshots to slides 6 and 7.
