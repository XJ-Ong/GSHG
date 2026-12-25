/*
 Member      : Member 1
 Item        : 7 SQL Queries (M1-Q1 to M1-Q7)
 Purpose     : Reservations and room availability
 Business rule supported : Overlapping stays, maintenance blocking, reservation statuses
 Depends on  : GSHG schema and seed data
 Conventions : "Active" stay = reservation status other than Cancelled.
               Stays are half-open [CheckInDate, CheckOutDate): a stay that checks out on the day another checks in does not overlap.
*/

USE GSHG;
GO

/* =========================================================
   M1-Q1 (i) Available rooms for a hotel, dates and category.
   Excludes rooms with an overlapping active stay or maintenance period.
   Default: hotel 1, Standard, 2026-12-10 to 2026-12-12  -> room 101
   Try 2026-12-21 to 2026-12-22 with category 'Suite' -> room 401 is excluded (reservation 12).
   ========================================================= */
DECLARE @HotelID INT = 1;
DECLARE @CategoryName VARCHAR(50) = 'Standard';
DECLARE @CheckIn DATE = '2026-12-10';
DECLARE @CheckOut DATE = '2026-12-12';

SELECT rm.RoomID, h.HotelName, rm.RoomNumber, rm.FloorNumber, rc.CategoryName, rm.IsAccessible
FROM ROOM rm
JOIN HOTEL h ON h.HotelID = rm.HotelID
JOIN ROOM_CATEGORY rc ON rc.RoomCategoryID = rm.RoomCategoryID
WHERE rm.HotelID = @HotelID
  AND rc.CategoryName = @CategoryName
  AND NOT EXISTS (          -- overlapping active stay
        SELECT 1
        FROM RESERVATION_ROOM rr
        JOIN RESERVATION r ON r.ReservationID = rr.ReservationID
        WHERE rr.RoomID = rm.RoomID
          AND r.ReservationStatus <> 'Cancelled'
          AND rr.CheckInDate  < @CheckOut
          AND rr.CheckOutDate > @CheckIn)
  AND NOT EXISTS (          -- overlapping maintenance (actual end if known, otherwise expected end)
        SELECT 1
        FROM ROOM_MAINTENANCE m
        WHERE m.RoomID = rm.RoomID
          AND m.MaintenanceStartDate < CAST(@CheckOut AS DATETIME2)
          AND ISNULL(m.ActualCompletionDate, m.ExpectedCompletionDate) > CAST(@CheckIn AS DATETIME2))
ORDER BY rm.RoomNumber;
GO


/* =========================================================
   M1-Q2 (ii) Confirmed reservations at a hotel.
   One row per booked room (a two-room reservation appears twice).
   Default: hotel 1 -> reservation 12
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
ORDER BY rr.CheckInDate, r.ReservationID;
GO


/* =========================================================
   M1-Q3 (iii) Every reservation with a textual status description.
   A no-show is stored as Cancelled + a NO_SHOW row, so the description separates
   "cancelled by the guest", "no-show" and a plain cancelled reservation.
   ========================================================= */
SELECT r.ReservationID,
       r.ReservationStatus,
       CASE
            WHEN r.ReservationStatus = 'Pending'     THEN 'Pending: waiting for confirmation'
            WHEN r.ReservationStatus = 'Confirmed'   THEN 'Confirmed: room is booked, guest has not arrived yet'
            WHEN r.ReservationStatus = 'Checked In'  THEN 'Checked in: guest is currently staying'
            WHEN r.ReservationStatus = 'Checked Out' THEN 'Checked out: stay completed'
            WHEN r.ReservationStatus = 'Cancelled' AND ns.NoShowID IS NOT NULL
                                                     THEN 'Cancelled: guest did not arrive by the check-in deadline (no-show)'
            WHEN r.ReservationStatus = 'Cancelled' AND c.CancellationID IS NOT NULL
                                                     THEN 'Cancelled: cancelled by the guest'
            WHEN r.ReservationStatus = 'Cancelled'   THEN 'Cancelled'
            ELSE 'Unknown status'
       END AS StatusDescription
FROM RESERVATION r
LEFT JOIN NO_SHOW ns ON ns.ReservationID = r.ReservationID
LEFT JOIN CANCELLATION c ON c.ReservationID = r.ReservationID
ORDER BY r.ReservationID;
GO


/* =========================================================
   M1-Q4 (iv) Room category booked most often at a hotel in a date range.
   Counts booked rooms (RESERVATION_ROOM rows) whose check-in date falls in the range,
   ignores cancelled reservations, and keeps ties with TOP (1) WITH TIES.
   Default: hotel 1, 2026-10-01 to 2026-12-31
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
   ========================================================= */
SELECT CASE WHEN GROUPING(h.HotelName) = 1 THEN '== GRAND TOTAL ==' ELSE h.HotelName END AS HotelName,
       CASE WHEN GROUPING(h.HotelName) = 1 THEN ''
            WHEN GROUPING(rc.CategoryName) = 1 THEN 'Hotel subtotal'
            ELSE rc.CategoryName END AS CategoryName,
       COUNT(DISTINCT r.ReservationID) AS ConfirmedReservations
FROM RESERVATION r
JOIN HOTEL h ON h.HotelID = r.HotelID
JOIN RESERVATION_ROOM rr ON rr.ReservationID = r.ReservationID
JOIN ROOM_CATEGORY rc ON rc.RoomCategoryID = rr.RoomCategoryID
WHERE r.ReservationStatus = 'Confirmed'
GROUP BY ROLLUP (h.HotelName, rc.CategoryName)
ORDER BY GROUPING(h.HotelName), h.HotelName, GROUPING(rc.CategoryName), rc.CategoryName;
GO


/* =========================================================
   M1-Q6 (vi) Hotels with no confirmed reservations in a month.
   "Confirmed" for a month means a stay overlapping the month on a reservation that is
   Confirmed, Checked In or Checked Out (a past month's confirmed bookings are checked out).
   Default: November 2026 -> both hotels (only cancelled stays fall in November).
   Try October (@Month = 10): none; December (@Month = 12): none.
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
          AND r.ReservationStatus IN ('Confirmed', 'Checked In', 'Checked Out')
          AND rr.CheckInDate  < @NextMonth
          AND rr.CheckOutDate > @MonthStart)
ORDER BY h.HotelName;
GO


/* =========================================================
   M1-Q7 (vii) EXTRA: monthly booking demand per hotel.
   For each hotel and check-in month: booked room-nights, number of reservations,
   average booking lead time (days between booking and check-in) and the change in
   room-nights against the previous month (LAG). Cancelled reservations are excluded.
   ========================================================= */
;WITH Stays AS (
    SELECT r.HotelID,
           DATEFROMPARTS(YEAR(rr.CheckInDate), MONTH(rr.CheckInDate), 1) AS StayMonth,
           r.ReservationID,
           DATEDIFF(DAY, rr.CheckInDate, rr.CheckOutDate) AS Nights,
           DATEDIFF(DAY, CAST(r.ReservationDate AS DATE), rr.CheckInDate) AS LeadDays
    FROM RESERVATION r
    JOIN RESERVATION_ROOM rr ON rr.ReservationID = r.ReservationID
    WHERE r.ReservationStatus <> 'Cancelled'
),
Monthly AS (
    SELECT HotelID, StayMonth,
           COUNT(DISTINCT ReservationID) AS Reservations,
           SUM(Nights) AS RoomNights,
           CAST(AVG(CAST(LeadDays AS DECIMAL(10,2))) AS DECIMAL(10,1)) AS AvgLeadTimeDays
    FROM Stays
    GROUP BY HotelID, StayMonth
)
SELECT h.HotelName,
       FORMAT(m.StayMonth, 'yyyy-MM') AS StayMonth,
       m.Reservations,
       m.RoomNights,
       m.AvgLeadTimeDays,
       LAG(m.RoomNights) OVER (PARTITION BY m.HotelID ORDER BY m.StayMonth) AS PreviousMonthRoomNights,
       m.RoomNights - LAG(m.RoomNights) OVER (PARTITION BY m.HotelID ORDER BY m.StayMonth) AS ChangeFromPreviousMonth
FROM Monthly m
JOIN HOTEL h ON h.HotelID = m.HotelID
ORDER BY h.HotelName, m.StayMonth;
GO
