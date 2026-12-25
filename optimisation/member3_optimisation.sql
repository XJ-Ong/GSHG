/*
 Member      : Member 3
 Item        : Optimisation Strategy
 Purpose     : Speed up the service-revenue and rate reports (M3-Q1 to M3-Q7)
 Approach    : Covering nonclustered indexes. Each one contains every column its query reads,
               so SQL Server answers from the index alone and never goes back to the table (no key lookups).
 Justification : The service reports filter by purchase date or by hotel service and then add up
                 Quantity * UnitPrice. A covering index on RESERVATION_SERVICE(PurchasedDateTime) turns the
                 monthly and date-range reports into index range scans. An index on HotelServiceID makes
                 the "never purchased" anti-join (Q3) and the revenue joins (Q4, Q5) cheap.
                 ROOM_RATE is searched by date range in Q1 and Q7 and gets a date-leading covering index.
 Depends on  : RESERVATION_SERVICE, HOTEL_SERVICE, ROOM_RATE
*/

USE GSHG;
GO

-- ServiceCharge is a persisted computed column, so these options must be ON when creating the index
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- 1. Date-range service reports (Q4, Q5, Q6)
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_RESERVATION_SERVICE_PurchasedDate' AND object_id = OBJECT_ID('dbo.RESERVATION_SERVICE'))
BEGIN
    CREATE NONCLUSTERED INDEX IX_RESERVATION_SERVICE_PurchasedDate
    ON dbo.RESERVATION_SERVICE (PurchasedDateTime)
    INCLUDE (ReservationID, HotelServiceID, Quantity, UnitPrice, ServiceCharge);
END
GO

-- 2. Joins from a hotel service to its purchases (Q3 anti-join, Q4, Q5)
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_RESERVATION_SERVICE_HotelService' AND object_id = OBJECT_ID('dbo.RESERVATION_SERVICE'))
BEGIN
    CREATE NONCLUSTERED INDEX IX_RESERVATION_SERVICE_HotelService
    ON dbo.RESERVATION_SERVICE (HotelServiceID)
    INCLUDE (ReservationID, PurchasedDateTime, Quantity, UnitPrice);
END
GO

-- 3. Services of one reservation (Q2, Q6)
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_RESERVATION_SERVICE_Reservation' AND object_id = OBJECT_ID('dbo.RESERVATION_SERVICE'))
BEGIN
    CREATE NONCLUSTERED INDEX IX_RESERVATION_SERVICE_Reservation
    ON dbo.RESERVATION_SERVICE (ReservationID)
    INCLUDE (HotelServiceID, PurchasedDateTime, Quantity, UnitPrice);
END
GO

-- 4. Rate range scans by date (Q1, Q7); the hotel + category + date key is already covered by UQ_ROOM_RATE
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_ROOM_RATE_RateDate' AND object_id = OBJECT_ID('dbo.ROOM_RATE'))
BEGIN
    CREATE NONCLUSTERED INDEX IX_ROOM_RATE_RateDate
    ON dbo.ROOM_RATE (RateDate)
    INCLUDE (HotelID, RoomCategoryID, NightlyRate);
END
GO
