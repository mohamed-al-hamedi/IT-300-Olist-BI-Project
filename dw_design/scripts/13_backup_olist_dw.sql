-- =====================================================
-- 13_backup_olist_dw.sql
-- Creates a compressed backup (.bak) of the Olist_DW database after the ETL process and validation.
-- Verifies the backup file to check its integrity.
-- =====================================================

USE master;

GO

BACKUP DATABASE Olist_DW
TO DISK = N'C:\olist_backup\Olist_DW.bak'
WITH INIT, COMPRESSION, CHECKSUM, STATS = 10;

GO

RESTORE VERIFYONLY FROM DISK = N'C:\olist_backup\Olist_DW.bak' WITH CHECKSUM;

GO
