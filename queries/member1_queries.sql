/*
 Member      : Member 1
 Item        : 7 SQL Queries (M1-Q1 to M1-Q7)
 Purpose     : Reservations and room availability
 Business rule supported : Overlapping stays, maintenance blocking, reservation statuses
 Depends on  : GSHG schema and seed data
 Conventions : A stay covers the nights from CheckInDate up to, but not including, CheckOutDate, so a guest can check in
               on the day another guest checks out. Two stays overlap when each one starts before the other one ends.
               A cancelled reservation holds no room. Any other stay holds its room until the day the guest really
               left, or the planned check-out date if the guest has not left yet.
*/

USE GSHG;
GO

/* =========================================================
   M1-Q1 (i) Available rooms for a hotel, dates and category.
   Excludes rooms with an overlapping active stay or maintenance period.
   Default: hotel 1, Standard, 2026-12-10 to 2026-12-12 -> room 101
   Try these, each returns no room:
     hotel 1, 'Suite',  2026-12-21 to 2026-12-22 -> room 401 is held by reservation 12
     hotel 1, 'Family', 2026-12-28 to 2026-12-30 -> room 301 is under maintenance
     hotel 2, 'Suite',  2027-02-10 to 2027-02-13 -> room 404 has a maintenance job that is overdue and still open
   ========================================================= */
DECLARE @HotelID INT = 1;
DECLARE @CategoryName VARCHAR(50) = 'Standard';
DECLARE @CheckIn DATE = '2026-12-10';
DECLARE @CheckOut DATE = '2026-12-12';

SELECT rm.RoomID, h.HotelName, rm.RoomNumber, rm.FloorNumber,
       rc.CategoryName, rm.IsAccessible
FROM ROOM rm
JOIN HOTEL h ON h.HotelID = rm.HotelID
JOIN ROOM_CATEGORY rc ON rc.RoomCategoryID = rm.RoomCategoryID
WHERE rm.HotelID = @HotelID
  AND rc.CategoryName = @CategoryName
  AND @CheckOut > @CheckIn      -- wrong dates return no room, not every room
  AND NOT EXISTS (              -- overlapping active stay
        SELECT 1
        FROM RESERVATION_ROOM rr
        JOIN RESERVATION r ON r.ReservationID = rr.ReservationID
        WHERE rr.RoomID = rm.RoomID
          AND r.ReservationStatus <> 'Cancelled'
          AND rr.CheckInDate < @CheckOut
          AND ISNULL(CAST(rr.ActualCheckOut AS DATE),
                     rr.CheckOutDate) > @CheckIn)
  AND NOT EXISTS (              -- overlapping maintenance
        SELECT 1
        FROM ROOM_MAINTENANCE m
        WHERE m.RoomID = rm.RoomID
          AND m.MaintenanceStartDate < CAST(@CheckOut AS DATETIME2)
          -- finished after the check-in date ...
          AND (m.ActualCompletionDate > CAST(@CheckIn AS DATETIME2)
               -- ... or still open: until the expected date, longer if overdue
               OR (m.ActualCompletionDate IS NULL
                   AND (m.ExpectedCompletionDate > CAST(@CheckIn AS DATETIME2)
                        OR m.ExpectedCompletionDate < SYSDATETIME()))))
ORDER BY rm.RoomNumber;
GO


/* =========================================================
   M1-Q2 (ii) Confirmed reservations at a hotel.
   One row per booked room (a two-room reservation appears twice).
   Default: hotel 1 -> reservations 15, 16 and 12
   ========================================================= */
DECLARE @HotelID INT = 1;

SELECT r.ReservationID,
       CONCAT(g.FirstName, ' ', g.LastName) AS GuestName,
       rc.CategoryName,
       rr.CheckInDate,
       rr.CheckOutDate
FROM RESERVATION r
JOIN GUEST g ON g.GuestID = r.GuestID
JOIN RESERVATION_ROOM rr ON rr.ReservationID = r.ReservationID
JOIN ROOM_CATEGORY rc ON rc.RoomCategoryID = rr.RoomCategoryID
WHERE r.HotelID = @HotelID
  AND r.ReservationStatus = 'Confirmed'
  AND rr.ActualCheckOut IS NULL  -- not left yet; allows the filtered index
ORDER BY rr.CheckInDate, r.ReservationID;
GO


/* =========================================================
   M1-Q3 (iii) Every reservation with a textual status description.
   A no-show is stored as Cancelled + a NO_SHOW row, so the description separates
   "cancelled by the guest", "no-show" and a plain cancelled reservation.
   CASE stops at the first true line, so the no-show line comes first.
   ========================================================= */
SELECT r.ReservationID,
       r.ReservationStatus,
       CASE
            WHEN r.ReservationStatus = 'Pending'
                THEN 'Pending: waiting for confirmation'
            WHEN r.ReservationStatus = 'Confirmed'
                THEN 'Confirmed: booked, guest not checked in yet'
            WHEN r.ReservationStatus = 'Checked In'
                THEN 'Checked in: guest is currently staying'
            WHEN r.ReservationStatus = 'Checked Out'
                THEN 'Checked out: stay completed'
            WHEN r.ReservationStatus = 'Cancelled' AND ns.NoShowID IS NOT NULL
                THEN 'Cancelled: no-show, guest did not arrive'
            WHEN r.ReservationStatus = 'Cancelled'
                 AND c.CancellationID IS NOT NULL
                THEN 'Cancelled: cancelled by the guest'
            WHEN r.ReservationStatus = 'Cancelled'
                THEN 'Cancelled'
            ELSE 'Unknown status'
       END AS StatusDescription
FROM RESERVATION r
LEFT JOIN NO_SHOW ns ON ns.ReservationID = r.ReservationID
LEFT JOIN CANCELLATION c ON c.ReservationID = r.ReservationID
ORDER BY r.ReservationID;
GO


/* =========================================================
   M1-Q4 (iv) Room category booked most often at a hotel in a date range.
   Counts booked rooms (RESERVATION_ROOM rows) whose check-in date falls in the range, so each booking is
   counted in one period only. Ignores cancelled reservations and keeps ties with TOP (1) WITH TIES.
   Default: hotel 1, 2026-10-01 to 2026-12-31 -> Standard, 3 rooms booked
   Try hotel 2 with the same dates -> no category is ahead, so all the tied categories are listed
   ========================================================= */
DECLARE @HotelID INT = 1;
DECLARE @StartDate DATE = '2026-10-01';
DECLARE @EndDate DATE = '2026-12-31';

SELECT TOP (1) WITH TIES
       rc.CategoryName,
       COUNT(*) AS RoomsBooked
FROM RESERVATION r
JOIN RESERVATION_ROOM rr ON rr.ReservationID = r.ReservationID
JOIN ROOM_CATEGORY rc ON rc.RoomCategoryID = rr.RoomCategoryID
WHERE r.HotelID = @HotelID
  AND r.ReservationStatus <> 'Cancelled'
  AND rr.CheckInDate >= @StartDate
  AND rr.CheckInDate <  DATEADD(DAY, 1, @EndDate)
GROUP BY rc.CategoryName
ORDER BY COUNT(*) DESC;
GO


/* =========================================================
   M1-Q5 (v) Confirmed reservations by hotel and room category,
   with hotel subtotals and a grand total (ROLLUP).
   COUNT(DISTINCT) counts reservations, not rooms. A reservation with a Deluxe and a Suite room counts once in
   each category but only once in the hotel subtotal, so a subtotal can be lower than the sum of its rows.
   HotelID is grouped together with HotelName, so two hotels with the same name would stay separate.
   Default seed: Bangkok 1, Kuala Lumpur 3, Singapore 1, grand total 5
   ========================================================= */
SELECT CASE WHEN GROUPING(h.HotelID) = 1 THEN '== GRAND TOTAL =='
            ELSE h.HotelName END AS HotelName,
       CASE WHEN GROUPING(h.HotelID) = 1 THEN ''
            WHEN GROUPING(rc.CategoryName) = 1 THEN 'Hotel subtotal'
            ELSE rc.CategoryName END AS CategoryName,
       COUNT(DISTINCT r.ReservationID) AS ConfirmedReservations
FROM RESERVATION r
JOIN HOTEL h ON h.HotelID = r.HotelID
JOIN RESERVATION_ROOM rr ON rr.ReservationID = r.ReservationID
JOIN ROOM_CATEGORY rc ON rc.RoomCategoryID = rr.RoomCategoryID
WHERE r.ReservationStatus = 'Confirmed'
  AND rr.ActualCheckOut IS NULL  -- not left yet; allows the filtered index
GROUP BY ROLLUP ((h.HotelID, h.HotelName), rc.CategoryName)
ORDER BY GROUPING(h.HotelID), h.HotelName, h.HotelID,
         GROUPING(rc.CategoryName), rc.CategoryName;
GO


/* =========================================================
   M1-Q6 (vi) Hotels with no confirmed reservations in a month.
   "Confirmed" for a month means a stay overlapping the month on a reservation that is
   Confirmed, Checked In or Checked Out (a past month's confirmed bookings are checked out).
   Default: November 2026 -> Bangkok, Jakarta and Singapore (their November stays were cancelled or no-shows)
   Try October (@Month = 10): none. December (@Month = 12): Jakarta.
   ========================================================= */
DECLARE @Year INT = 2026;
DECLARE @Month INT = 11;
DECLARE @MonthStart DATE = DATEFROMPARTS(@Year, @Month, 1);
DECLARE @NextMonth DATE = DATEADD(MONTH, 1, @MonthStart);

SELECT h.HotelID, h.HotelName
FROM HOTEL h
WHERE NOT EXISTS (
        SELECT 1
        FROM RESERVATION r
        JOIN RESERVATION_ROOM rr ON rr.ReservationID = r.ReservationID
        WHERE r.HotelID = h.HotelID
          AND r.ReservationStatus IN ('Confirmed', 'Checked In',
                                      'Checked Out')
          AND rr.CheckInDate  < @NextMonth
          AND rr.CheckOutDate > @MonthStart)
ORDER BY h.HotelName;
GO


/* =========================================================
   M1-Q7 (vii) EXTRA: monthly booking demand per hotel.
   For each hotel and check-in month: number of reservations, booked room-nights,
   average booking lead time (days between booking and check-in) and the change in
   room-nights against the previous month (LAG). Cancelled reservations are excluded.
   LAG reads the previous ROW. The Months list adds a row for every month, so a month
   with no bookings shows 0 and the previous row is always the previous month.
   ========================================================= */
;WITH Monthly AS (          -- demand per hotel and check-in month
    SELECT r.HotelID,
           DATEFROMPARTS(YEAR(rr.CheckInDate),
                         MONTH(rr.CheckInDate), 1) AS StayMonth,
           COUNT(DISTINCT r.ReservationID) AS Reservations,
           SUM(DATEDIFF(DAY, rr.CheckInDate, rr.CheckOutDate)) AS RoomNights,
           CAST(AVG(1.0 * DATEDIFF(DAY, r.ReservationDate, rr.CheckInDate))
                AS DECIMAL(10,1)) AS AvgLeadTimeDays
    FROM RESERVATION r
    JOIN RESERVATION_ROOM rr ON rr.ReservationID = r.ReservationID
    WHERE r.ReservationStatus <> 'Cancelled'
    GROUP BY r.HotelID,
             DATEFROMPARTS(YEAR(rr.CheckInDate), MONTH(rr.CheckInDate), 1)
),
Months AS (                 -- every month from the first to the last booking
    SELECT MIN(StayMonth) AS StayMonth, MAX(StayMonth) AS LastMonth
    FROM Monthly
    HAVING COUNT(*) > 0     -- no bookings at all: no months
    UNION ALL
    SELECT DATEADD(MONTH, 1, StayMonth), LastMonth
    FROM Months
    WHERE StayMonth < LastMonth
),
Demand AS (                 -- one row per hotel and month, 0 if no bookings
    SELECT h.HotelID, h.HotelName, mo.StayMonth,
           ISNULL(m.Reservations, 0) AS Reservations,
           ISNULL(m.RoomNights, 0)   AS RoomNights,
           m.AvgLeadTimeDays
    FROM HOTEL h
    CROSS JOIN Months mo
    LEFT JOIN Monthly m ON m.HotelID = h.HotelID
                       AND m.StayMonth = mo.StayMonth
)
SELECT HotelName,
       CONVERT(CHAR(7), StayMonth, 120) AS StayMonth,   -- yyyy-mm
       Reservations,
       RoomNights,
       AvgLeadTimeDays,
       LAG(RoomNights) OVER (PARTITION BY HotelID
                             ORDER BY StayMonth) AS PreviousMonthRoomNights,
       RoomNights - LAG(RoomNights) OVER (PARTITION BY HotelID
                             ORDER BY StayMonth) AS ChangeFromPreviousMonth
FROM Demand
ORDER BY HotelName, StayMonth
OPTION (MAXRECURSION 1200);     -- allows up to 100 years of months
GO
