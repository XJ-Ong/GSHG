/*
 Member      : Member 3
 Item        : Optimisation Strategy
 Purpose     : Report optional-service charges and nightly rates (M3-Q1 to M3-Q7)
 Approach    : Precompute service charges and support the reports with covering nonclustered indexes.
               In schema/create_tables.sql, RESERVATION_SERVICE defines ServiceCharge as
               (Quantity * UnitPrice) PERSISTED. SQL Server stores the amount for each purchase
               and updates it when the quantity or purchase price changes.
 Justification : Q2 reads the charge directly. Q4, Q5 and Q6 sum the same amounts.
                 Persisting the charge costs storage and work on writes. Including it in the
                 indexes below can reduce lookups when SQL Server uses those indexes.
                 Q2 also displays Quantity and UnitPrice, so the reservation index retains both.
 Depends on  : RESERVATION_SERVICE, ROOM_RATE
*/

USE GSHG;
GO

-- Required session settings for indexes that include a computed column.
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET NUMERIC_ROUNDABORT OFF;
GO

-- 1. Date-range service reports (Q4, Q6)
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_RESERVATION_SERVICE_PurchasedDate' AND object_id = OBJECT_ID('dbo.RESERVATION_SERVICE'))
BEGIN
    CREATE NONCLUSTERED INDEX IX_RESERVATION_SERVICE_PurchasedDate
    ON dbo.RESERVATION_SERVICE (PurchasedDateTime)
    INCLUDE (ReservationID, HotelServiceID, ServiceCharge);
END
GO

-- 2. Joins from a hotel service to its purchases (Q3 anti-join, Q4, Q5)
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_RESERVATION_SERVICE_HotelService' AND object_id = OBJECT_ID('dbo.RESERVATION_SERVICE'))
BEGIN
    CREATE NONCLUSTERED INDEX IX_RESERVATION_SERVICE_HotelService
    ON dbo.RESERVATION_SERVICE (HotelServiceID)
    INCLUDE (ReservationID, PurchasedDateTime, ServiceCharge);
END
GO

-- 3. Services of one reservation (Q2, Q6)
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_RESERVATION_SERVICE_Reservation' AND object_id = OBJECT_ID('dbo.RESERVATION_SERVICE'))
BEGIN
    CREATE NONCLUSTERED INDEX IX_RESERVATION_SERVICE_Reservation
    ON dbo.RESERVATION_SERVICE (ReservationID)
    INCLUDE (HotelServiceID, PurchasedDateTime, Quantity, UnitPrice, ServiceCharge);
END
GO

-- 4. Date-range rate summary (Q7). Q1 can use UQ_ROOM_RATE for hotel and category.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_ROOM_RATE_RateDate' AND object_id = OBJECT_ID('dbo.ROOM_RATE'))
BEGIN
    CREATE NONCLUSTERED INDEX IX_ROOM_RATE_RateDate
    ON dbo.ROOM_RATE (RateDate)
    INCLUDE (HotelID, RoomCategoryID, NightlyRate);
END
GO
