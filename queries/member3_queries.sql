/*
 Member      : Member 3
 Item        : 7 SQL Queries (M3-Q1 to M3-Q7)
 Purpose     : Room rates and optional services
 Depends on  : GSHG schema and seed data
 Conventions : Q2, Q4, Q5 and Q6 use the persisted ServiceCharge (Quantity * UnitPrice).
               UnitPrice is recorded at purchase, so later changes to hotel prices do not alter old charges.
               Reservations with status 'Cancelled' are excluded from revenue.
*/

USE GSHG;
GO

/* =========================================================
   M3-Q1 (i) Regular nightly rate and rate after a 10% promotional discount
   for Deluxe rooms at a specified hotel.
   ========================================================= */
DECLARE @HotelID INT = 1;

SELECT h.HotelName,
       rc.CategoryName,
       rt.RateDate,
       rt.NightlyRate                       AS RegularNightlyRate,
       CAST(rt.NightlyRate * 0.90 AS DECIMAL(10,2)) AS PromotionalRate_10PercentOff
FROM ROOM_RATE rt
JOIN HOTEL h ON h.HotelID = rt.HotelID
JOIN ROOM_CATEGORY rc ON rc.RoomCategoryID = rt.RoomCategoryID
WHERE rt.HotelID = @HotelID
  AND rc.CategoryName = 'Deluxe'
ORDER BY rt.RateDate;
GO


/* =========================================================
   M3-Q2 (ii) Optional services selected for a reservation:
   quantity, charging basis and calculated charge.
   Default: reservation 1 (breakfast 2 x 35.00 = 70.00, airport transfer 1 x 90.00)
   ========================================================= */
DECLARE @ReservationID INT = 1;

SELECT rs.ReservationID,
       s.ServiceName,
       hs.ChargingBasis,
       rs.Quantity,
       rs.UnitPrice,
       rs.ServiceCharge AS CalculatedCharge,
       rs.PurchasedDateTime
FROM RESERVATION_SERVICE rs
JOIN HOTEL_SERVICE hs ON hs.HotelServiceID = rs.HotelServiceID
JOIN SERVICE s ON s.ServiceID = hs.ServiceID
WHERE rs.ReservationID = @ReservationID
ORDER BY rs.PurchasedDateTime;
GO


/* =========================================================
   M3-Q3 (iii) Optional services that have never been purchased.
   A service is offered per hotel (HOTEL_SERVICE), so the query lists each
   hotel's offering that no reservation has bought.
   ========================================================= */
SELECT h.HotelName, s.ServiceName, s.ServiceType, hs.ChargingBasis, hs.UnitPrice, hs.IsActive
FROM HOTEL_SERVICE hs
JOIN HOTEL h ON h.HotelID = hs.HotelID
JOIN SERVICE s ON s.ServiceID = hs.ServiceID
WHERE NOT EXISTS (
        SELECT 1 FROM RESERVATION_SERVICE rs
        WHERE rs.HotelServiceID = hs.HotelServiceID)
ORDER BY h.HotelName, s.ServiceName;
GO

-- Variant: services that no hotel has ever sold (group-wide). Returns no rows with the current seed.
SELECT s.ServiceID, s.ServiceName, s.ServiceType
FROM SERVICE s
WHERE NOT EXISTS (
        SELECT 1
        FROM HOTEL_SERVICE hs
        JOIN RESERVATION_SERVICE rs ON rs.HotelServiceID = hs.HotelServiceID
        WHERE hs.ServiceID = s.ServiceID);
GO


/* =========================================================
   M3-Q4 (iv) Total value of breakfast packages sold by each hotel in a month.
   Hotels with no breakfast sales still appear with 0.00.
   Default: October 2026 -> Kuala Lumpur 70.00, Johor Bahru 0.00
   ========================================================= */
DECLARE @Year INT = 2026;
DECLARE @Month INT = 10;
DECLARE @MonthStart DATE = DATEFROMPARTS(@Year, @Month, 1);

SELECT h.HotelID, h.HotelName,
       ISNULL(SUM(x.Charge), 0) AS BreakfastValueSold
FROM HOTEL h
LEFT JOIN (
        SELECT hs.HotelID, rs.ServiceCharge AS Charge
        FROM RESERVATION_SERVICE rs
        JOIN HOTEL_SERVICE hs ON hs.HotelServiceID = rs.HotelServiceID
        JOIN SERVICE s ON s.ServiceID = hs.ServiceID
        JOIN RESERVATION r ON r.ReservationID = rs.ReservationID
        WHERE s.ServiceName = 'Breakfast'
          AND r.ReservationStatus <> 'Cancelled'
          AND rs.PurchasedDateTime >= @MonthStart
          AND rs.PurchasedDateTime <  DATEADD(MONTH, 1, @MonthStart)
     ) x ON x.HotelID = h.HotelID
GROUP BY h.HotelID, h.HotelName
ORDER BY BreakfastValueSold DESC, h.HotelName;
GO


/* =========================================================
   M3-Q5 (v) Optional-service revenue by hotel and service type,
   with hotel subtotals and a grand total (ROLLUP).
   ========================================================= */
SELECT CASE WHEN GROUPING(h.HotelName) = 1 THEN '== GRAND TOTAL ==' ELSE h.HotelName END AS HotelName,
       CASE WHEN GROUPING(h.HotelName) = 1 THEN ''
            WHEN GROUPING(s.ServiceType) = 1 THEN 'Hotel subtotal'
            ELSE s.ServiceType END AS ServiceType,
       SUM(rs.ServiceCharge) AS ServiceRevenue
FROM RESERVATION_SERVICE rs
JOIN RESERVATION r ON r.ReservationID = rs.ReservationID
JOIN HOTEL_SERVICE hs ON hs.HotelServiceID = rs.HotelServiceID
JOIN HOTEL h ON h.HotelID = hs.HotelID
JOIN SERVICE s ON s.ServiceID = hs.ServiceID
WHERE r.ReservationStatus <> 'Cancelled'
GROUP BY ROLLUP (h.HotelName, s.ServiceType)
ORDER BY GROUPING(h.HotelName), h.HotelName, GROUPING(s.ServiceType), s.ServiceType;
GO


/* =========================================================
   M3-Q6 (vi) Five reservations with the highest optional-service charges
   in a date range (by purchase date).
   ========================================================= */
DECLARE @StartDate DATE = '2026-10-01';
DECLARE @EndDate DATE = '2026-12-31';

SELECT TOP (5)
       rs.ReservationID,
       CONCAT(g.FirstName, ' ', g.LastName) AS GuestName,
       COUNT(*) AS ServicePurchases,
       SUM(rs.ServiceCharge) AS TotalServiceCharge
FROM RESERVATION_SERVICE rs
JOIN RESERVATION r ON r.ReservationID = rs.ReservationID
JOIN GUEST g ON g.GuestID = r.GuestID
WHERE r.ReservationStatus <> 'Cancelled'
  AND rs.PurchasedDateTime >= @StartDate
  AND rs.PurchasedDateTime <  DATEADD(DAY, 1, @EndDate)
GROUP BY rs.ReservationID, g.FirstName, g.LastName
ORDER BY TotalServiceCharge DESC, rs.ReservationID;
GO


/* =========================================================
   M3-Q7 (vii) EXTRA: average, lowest and highest nightly rate by hotel and
   room category in a date range, with the number of rate records found.
   Each ROOM_RATE row is the rate that takes effect on its date, so the
   average is a simple average of the rate records in the range (not
   weighted by the number of days each rate applies).
   Helps compare how the two hotels price each category.
   ========================================================= */
DECLARE @StartDate DATE = '2026-10-01';
DECLARE @EndDate DATE = '2026-11-30';

SELECT h.HotelName,
       rc.CategoryName,
       COUNT(*) AS RateRecords,
       CAST(AVG(rt.NightlyRate) AS DECIMAL(10,2)) AS AverageNightlyRate,
       MIN(rt.NightlyRate) AS LowestRate,
       MAX(rt.NightlyRate) AS HighestRate
FROM ROOM_RATE rt
JOIN HOTEL h ON h.HotelID = rt.HotelID
JOIN ROOM_CATEGORY rc ON rc.RoomCategoryID = rt.RoomCategoryID
WHERE rt.RateDate BETWEEN @StartDate AND @EndDate
GROUP BY h.HotelName, rc.CategoryName
ORDER BY h.HotelName, AverageNightlyRate DESC;
GO