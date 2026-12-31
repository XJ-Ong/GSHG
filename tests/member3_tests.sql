/*
 Member      : Member 3
 Item        : Verification / test script (NOT part of the build)
 Purpose     : Show that the constraints, trigger and procedure enforce their rules.
               Every change is rolled back or deleted, so the seed data is left untouched.
 Depends on  : create_tables.sql + seed_data.sql loaded, then Member 3's constraint, trigger and procedure scripts
*/

USE GSHG;
GO

PRINT '=== CONSTRAINT: quantity must be > 0 (expect BLOCK) ===';
BEGIN TRY
    INSERT INTO RESERVATION_SERVICE (ReservationID, HotelServiceID, Quantity, UnitPrice)
    VALUES (1, 1, 0, 35.00);
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== CONSTRAINT: nightly rate must be > 0 (expect BLOCK) ===';
BEGIN TRY
    INSERT INTO ROOM_RATE (HotelID, RoomCategoryID, RateDate, NightlyRate) VALUES (1, 1, '2027-06-01', -10.00);
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== TRIGGER: hotel 2 service bought on a hotel 1 reservation (expect ROLLBACK) ===';
-- HotelServiceID 4 is breakfast at hotel 2; reservation 1 is at hotel 1.
BEGIN TRY
    INSERT INTO RESERVATION_SERVICE (ReservationID, HotelServiceID, Quantity, UnitPrice)
    VALUES (1, 4, 2, 30.00);
    PRINT '   UNEXPECTED: insert succeeded.';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== TRIGGER: valid purchase (hotel 1 parking on reservation 12) (expect SUCCESS, then removed) ===';
BEGIN TRY
    INSERT INTO RESERVATION_SERVICE (ReservationID, HotelServiceID, Quantity, UnitPrice)
    VALUES (12, 3, 1, 15.00);
    PRINT '   OK: purchase accepted.';
    DELETE FROM RESERVATION_SERVICE WHERE ReservationID = 12 AND HotelServiceID = 3;
    PRINT '   (cleanup) test purchase removed.';
END TRY
BEGIN CATCH
    PRINT '   UNEXPECTED BLOCK -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '=== PROCEDURE: sp_GenerateRoomRates (hotel 1, Standard, 2027-01-01 to 2027-01-07) (expect 7 created) ===';
EXEC sp_GenerateRoomRates @HotelID = 1, @RoomCategoryID = 1,
     @StartDate = '2027-01-01', @EndDate = '2027-01-07',
     @WeekdayRate = 180.00, @WeekendRate = 220.00;

PRINT '=== PROCEDURE: run again (expect 0 created, 7 skipped) ===';
EXEC sp_GenerateRoomRates @HotelID = 1, @RoomCategoryID = 1,
     @StartDate = '2027-01-01', @EndDate = '2027-01-07',
     @WeekdayRate = 180.00, @WeekendRate = 220.00;

PRINT '=== Generated rates (Friday 2027-01-01 and Saturday 2027-01-02 should be 220.00) ===';
SELECT RateDate, DATENAME(WEEKDAY, RateDate) AS DayName, NightlyRate
FROM ROOM_RATE
WHERE HotelID = 1 AND RoomCategoryID = 1 AND RateDate BETWEEN '2027-01-01' AND '2027-01-07'
ORDER BY RateDate;

-- Cleanup so the seed data is left untouched.
DELETE FROM ROOM_RATE
WHERE HotelID = 1 AND RoomCategoryID = 1 AND RateDate BETWEEN '2027-01-01' AND '2027-01-07';
PRINT '   (cleanup) generated rates removed.';
GO

/* =========================================================
   OPTIMISATION: Verify persisted computed column
   ========================================================= */

SELECT
    name AS ColumnName,
    definition AS CalculationFormula,
    is_persisted AS IsPersisted
FROM sys.computed_columns
WHERE object_id = OBJECT_ID('dbo.RESERVATION_SERVICE')
AND name = 'ServiceCharge';

SELECT
    ReservationServiceID,
    Quantity,
    UnitPrice,
    ServiceCharge
FROM RESERVATION_SERVICE;
GO

/* =========================================================
   OPTIMISATION: Verify nonclustered indexes
   ========================================================= */

SELECT
    OBJECT_NAME(i.object_id) AS TableName,
    i.name AS IndexName,
    i.type_desc AS IndexType,
    i.has_filter,
    i.filter_definition
FROM sys.indexes i
WHERE i.name IN (
    'IX_RESERVATION_SERVICE_PurchasedDate',
    'IX_RESERVATION_SERVICE_HotelService',
    'IX_RESERVATION_SERVICE_Reservation',
    'IX_ROOM_RATE_RateDate'
)
ORDER BY TableName, IndexName;


PRINT 'All Member 3 tests complete. Seed data unchanged.';
GO

