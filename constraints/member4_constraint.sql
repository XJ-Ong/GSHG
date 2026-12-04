
USE GSHG;
GO

/* ==========================================
   MEMBER 4 - CONSTRAINT
   Ensure cancellation charge is not negative
   ========================================== */

IF NOT EXISTS
(
    SELECT 1
    FROM sys.check_constraints
    WHERE name = 'CK_CANCELLATION_CHARGE'
      AND parent_object_id = OBJECT_ID('dbo.CANCELLATION')
)
BEGIN
    ALTER TABLE dbo.CANCELLATION
    ADD CONSTRAINT CK_CANCELLATION_CHARGE
    CHECK (CancellationCharge >= 0);
END;
GO
