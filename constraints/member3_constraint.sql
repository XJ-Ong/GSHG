/*
 Member      : Member 3
 Item        : Constraint
 Purpose     : Keep rates, service prices and service quantities valid
 Business rule supported : Rates vary by hotel, category and date; services are charged per person, per room or per reservation
 Approach    : CHECK constraints (re-runnable) on ROOM_RATE, HOTEL_SERVICE and RESERVATION_SERVICE.
               Uniqueness of one rate per hotel, category and date is already enforced by UQ_ROOM_RATE.
 Justification : A zero or negative rate, a negative price or a purchase of zero units would corrupt every revenue report
                 (M3-Q4 to Q6, M5 billing). The engine rejects them on every insert/update.
 Depends on  : ROOM_RATE, HOTEL_SERVICE, RESERVATION_SERVICE
*/

USE GSHG;
GO

-- 1. A nightly rate must be positive
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_ROOM_RATE_NightlyRate' AND parent_object_id = OBJECT_ID('dbo.ROOM_RATE'))
BEGIN
    ALTER TABLE dbo.ROOM_RATE ADD CONSTRAINT CK_ROOM_RATE_NightlyRate CHECK (NightlyRate > 0);
END
GO

-- 2. A hotel's service price cannot be negative, and the charging basis must be one of the three allowed values
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_HOTEL_SERVICE_Price' AND parent_object_id = OBJECT_ID('dbo.HOTEL_SERVICE'))
BEGIN
    ALTER TABLE dbo.HOTEL_SERVICE ADD CONSTRAINT CK_HOTEL_SERVICE_Price CHECK (UnitPrice >= 0);
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_HOTEL_SERVICE_ChargingBasis' AND parent_object_id = OBJECT_ID('dbo.HOTEL_SERVICE'))
BEGIN
    ALTER TABLE dbo.HOTEL_SERVICE
    ADD CONSTRAINT CK_HOTEL_SERVICE_ChargingBasis
    CHECK (ChargingBasis IN ('Per Person', 'Per Room', 'Per Reservation'));
END
GO

-- 3. A purchase must be for at least one unit at a non-negative price
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_RESERVATION_SERVICE_QtyPrice' AND parent_object_id = OBJECT_ID('dbo.RESERVATION_SERVICE'))
BEGIN
    ALTER TABLE dbo.RESERVATION_SERVICE
    ADD CONSTRAINT CK_RESERVATION_SERVICE_QtyPrice
    CHECK (Quantity > 0 AND UnitPrice >= 0);
END
GO
