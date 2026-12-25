# Olist SSIS solution

Nine packages, all in `Olist All Dimensions SSIS/`.

| Package | Role | Status |
|---|---|---|
| Load_Staging | Execute SQL tasks run BULK INSERT for the 9 CSV files, then check the row counts | New, run it in Visual Studio |
| Load_Dim_Geography, Date, Customer, Seller, Product, Payment | One data flow per dimension | Executed successfully, row counts match |
| Load_Fact_Sales | One data flow: staging query, 7 Lookups for the surrogate keys, Derived Column (-1 for no match), fast load | New, run it in Visual Studio |
| Master | Runs the 8 packages above in order | New, run it in Visual Studio |

## Setup

1. Run `dw_design/scripts` 01, 02 (once), 03, 04, 08 (once, creates `Fact_Sales`) and 11.
2. Open `Olist All Dimensions SSIS.slnx` in Visual Studio. Test both connections (Olist_DW, Olist_Staging).
3. `Load_Staging` reads the CSVs from the package variable `User::DataFolder` (default `C:\olist_data\`). Change it if your folder differs. The SQL Server service account must be able to read that folder (same rule as script 02).

## Execute

Right-click `Master.dtsx`, Execute Package. Or run the packages one at a time in the order of the table. Then run `dw_design/scripts/09_validation.sql` and `12_etl_reconciliation.sql`.

## Design

Dimension packages: Ensure Unknown Member > Clear Dimension > Data Flow Task > Log Row Counts.
`Load_Fact_Sales`: Clear Fact Table > Data Flow Task > Log Row Counts.

Fact data flow:
OLE DB Source (staging query from script 08) > Count Rows Read > LKP Date > LKP Customer > LKP Seller > LKP Product > LKP Payment > LKP Customer Geography > LKP Seller Geography > Handle Null Keys > OLE DB Destination.

- Each Lookup uses full cache on `Olist_DW`. Rows without a match are not rejected: the key stays NULL and `Handle Null Keys` replaces it with `-1` (the Unknown member). This gives the same result as script 08 (3 payment keys = -1).
- The two geography Lookups join on the zip code returned by LKP Customer and LKP Seller.
- Re-runnable: every package empties its target first (dimensions keep the -1 row), so two runs give the same counts.
- Rejected rows = `rows_read - rows_loaded` in `Etl_Log` (view `vw_Etl_Reconciliation`). Errors fail the component and are written to `Etl_Error_Log` by an OnError handler.
- Each dimension package empties `Fact_Sales` (foreign keys). `Master` loads the fact last.

## Validation checklist (dimension packages)

| Check | Geography | Date | Customer | Seller | Product | Payment |
|---|---|---|---|---|---|---|
| Opens in the designer | yes | yes | yes | yes | yes | yes |
| Executes with all tasks green | yes | yes | yes | yes | yes | yes |
| `Etl_Log` rows match the expected count | yes | yes | yes | yes | yes | yes |
| One row with key -1 remains | yes | yes | yes | yes | yes | yes |
| Second run gives the same count | | | | | | |

For the three new packages tick the same checks after the first run.

## If a new package shows a red icon

- "Metadata is out of synchronization" on a Lookup: double-click the Lookup, click OK, save. Visual Studio refreshes the reference columns.
- Anything else: copy the full text of the Error List.
- Fallback: `08_create_and_load_fact_sales.sql` loads `Fact_Sales` in T-SQL with the same result (112,650 rows).
