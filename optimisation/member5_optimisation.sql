/*
 Member      : Member 5
 Item        : Optimisation Strategy
 Purpose     : Keep the payment history manageable as it grows (M5-Q1, Q2, Q5, sp_GenerateFinalBill,
               trg_ValidatePaymentBalance, which all read PAYMENT)
 Approach    : Horizontal partitioning (W10 technique). PAYMENT is split into monthly partitions by PaymentDate
               using a partition function and a partition scheme. All rows stay in one logical table; no query
               has to change.
 Justification : PAYMENT is the table that grows fastest (every payment and refund adds a row, forever) and it is
                 mostly read by date. With partitioning, a query that filters on PaymentDate reads only the
                 partitions that hold those months (partition elimination), old months can be archived or
                 maintained separately, and index maintenance can be done per partition.
                 Trade-off: the partitioning column must be part of the clustered key, so the clustered index is
                 (PaymentDate, PaymentID) and the primary key on PaymentID becomes NONCLUSTERED. With the small
                 seed data the speed-up is small; the benefit appears as the table grows.
 Depends on  : PAYMENT
*/

USE GSHG;
GO

SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- 0. Clean-up: remove the index-only version of this script (covering and filtered indexes)
DROP INDEX IF EXISTS IX_BILL_LINE_Bill_Type    ON dbo.BILL_LINE;
DROP INDEX IF EXISTS IX_ROOM_MAINTENANCE_Open  ON dbo.ROOM_MAINTENANCE;
GO

-- 0b. Support BILL_LINE lookups by bill (trg_ValidateBillLineBalance, trg_ValidatePaymentBalance, Q1/Q2/Q6)
DROP INDEX IF EXISTS IX_BILL_LINE_Bill ON dbo.BILL_LINE;
GO
CREATE NONCLUSTERED INDEX IX_BILL_LINE_Bill
ON dbo.BILL_LINE (BillID)
INCLUDE (LineType, LineAmount);
GO

-- 1. Partition function: one partition per month (RANGE RIGHT = the boundary date starts a new partition)
--    P1: before 2026-10-01 | P2: Oct 2026 | P3: Nov 2026 | P4: Dec 2026
--    P5: Jan 2027 | P6: Feb 2027 | P7: 2027-03-01 onward
IF NOT EXISTS (SELECT 1 FROM sys.partition_functions WHERE name = 'pf_PaymentMonth')
    CREATE PARTITION FUNCTION pf_PaymentMonth (DATETIME2)
    AS RANGE RIGHT FOR VALUES ('2026-10-01', '2026-11-01', '2026-12-01',
                               '2027-01-01', '2027-02-01', '2027-03-01');
GO

-- 2. Partition scheme: maps the partitions to a filegroup (all on PRIMARY here)
IF NOT EXISTS (SELECT 1 FROM sys.partition_schemes WHERE name = 'ps_PaymentMonth')
    CREATE PARTITION SCHEME ps_PaymentMonth
    AS PARTITION pf_PaymentMonth ALL TO ([PRIMARY]);
GO

-- 3. Move PAYMENT onto the scheme (runs once; nothing references PAYMENT, so the primary key can be replaced)
IF NOT EXISTS (
    SELECT 1
    FROM sys.indexes AS i
    JOIN sys.partition_schemes AS ps ON ps.data_space_id = i.data_space_id
    WHERE i.object_id = OBJECT_ID('dbo.PAYMENT') AND i.index_id = 1
)
BEGIN
    SET XACT_ABORT ON;
    BEGIN TRANSACTION;

    -- 3a. Drop the existing clustered primary key (its name is system-generated, so look it up)
    DECLARE @pk SYSNAME, @sql NVARCHAR(MAX);
    SELECT @pk = name FROM sys.key_constraints
    WHERE parent_object_id = OBJECT_ID('dbo.PAYMENT') AND type = 'PK';
    IF @pk IS NOT NULL
    BEGIN
        SET @sql = N'ALTER TABLE dbo.PAYMENT DROP CONSTRAINT ' + QUOTENAME(@pk);
        EXEC sp_executesql @sql;
    END

    -- 3b. Clustered index on the partition scheme; the partitioning column is in the key
    CREATE UNIQUE CLUSTERED INDEX CIX_PAYMENT_Date_ID
    ON dbo.PAYMENT (PaymentDate, PaymentID)
    ON ps_PaymentMonth (PaymentDate);

    -- 3c. Keep PaymentID unique with a nonclustered primary key
    ALTER TABLE dbo.PAYMENT
    ADD CONSTRAINT PK_PAYMENT PRIMARY KEY NONCLUSTERED (PaymentID) ON [PRIMARY];

    COMMIT TRANSACTION;
END
GO

-- 4. Payments by bill, aligned with the partitions (Q1, Q2, Q5, trg_ValidatePaymentBalance)
DROP INDEX IF EXISTS IX_PAYMENT_Bill ON dbo.PAYMENT;
GO
CREATE NONCLUSTERED INDEX IX_PAYMENT_Bill
ON dbo.PAYMENT (BillID)
INCLUDE (PaymentAmount, PaymentType)
ON ps_PaymentMonth (PaymentDate);
GO

-- 5. Verify: rows per partition (seed data: 7 payments, all in October 2026 = partition 2)
SELECT p.partition_number,
       p.rows,
       CASE WHEN p.partition_number = 1 THEN NULL
            ELSE CAST(rv.value AS DATETIME2) END AS FromDate_Inclusive
FROM sys.partitions AS p
JOIN sys.indexes AS i ON i.object_id = p.object_id AND i.index_id = p.index_id
LEFT JOIN sys.partition_functions AS pf ON pf.name = 'pf_PaymentMonth'
LEFT JOIN sys.partition_range_values AS rv
       ON rv.function_id = pf.function_id AND rv.boundary_id = p.partition_number - 1
WHERE p.object_id = OBJECT_ID('dbo.PAYMENT') AND i.name = 'CIX_PAYMENT_Date_ID'
ORDER BY p.partition_number;
GO

-- 6. Verify: which partition each payment is stored in
SELECT PaymentID, BillID, PaymentDate,
       $PARTITION.pf_PaymentMonth(PaymentDate) AS PartitionNumber
FROM dbo.PAYMENT
ORDER BY PaymentDate;
GO

-- 7. Partition elimination demo: turn on "Include Actual Execution Plan" (Ctrl+M) and run.
--    The Clustered Index Seek / Scan properties show "Actual Partition Count = 1" (only the October partition is read).
SELECT PaymentID, BillID, PaymentAmount
FROM dbo.PAYMENT
WHERE PaymentDate >= '2026-10-01' AND PaymentDate < '2026-11-01';
GO

/* Maintenance (not run): add the next month before payments arrive for it
   ALTER PARTITION SCHEME ps_PaymentMonth NEXT USED [PRIMARY];
   ALTER PARTITION FUNCTION pf_PaymentMonth() SPLIT RANGE ('2027-02-01');
*/
