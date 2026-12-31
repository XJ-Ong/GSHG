/*
 Member      : Member 5
 Item        : 7 SQL Queries (M5-Q1 to M5-Q7)
 Purpose     : Billing, payments and maintenance
 Depends on  : GSHG schema and seed data
 Conventions : Bill total = SUM(BILL_LINE.LineAmount) (discount lines are negative).
               Net paid = payments - refunds. Outstanding balance = bill total - net paid.
*/

USE GSHG;
GO

/* =========================================================
   M5-Q1 (i) Room charges, service charges, discounts, payments and outstanding balance
   for a specified reservation.
   Default: reservation 1 -> rooms 1320.00, services 160.00, discount -50.00, total 1430.00, paid 1430.00, balance 0.00
   Try reservation 5 -> balance 355.00
   ========================================================= */
DECLARE @ReservationID INT = 1;

SELECT b.ReservationID,
       b.BillID,
       ISNULL(l.RoomCharges, 0)      AS RoomCharges,
       ISNULL(l.ServiceCharges, 0)   AS ServiceCharges,
       ISNULL(l.ExtraItemCharges, 0) AS ExtraItemCharges,
       ISNULL(l.Discounts, 0)        AS Discounts,
       ISNULL(l.BillTotal, 0)        AS BillTotal,
       ISNULL(p.PaymentsReceived, 0) AS PaymentsReceived,
       ISNULL(p.Refunds, 0)          AS Refunds,
       ISNULL(l.BillTotal, 0) - (ISNULL(p.PaymentsReceived, 0) - ISNULL(p.Refunds, 0)) AS OutstandingBalance
FROM BILL b
OUTER APPLY (
        SELECT SUM(CASE WHEN LineType = 'Room'       THEN LineAmount END) AS RoomCharges,
               SUM(CASE WHEN LineType = 'Service'    THEN LineAmount END) AS ServiceCharges,
               SUM(CASE WHEN LineType = 'Extra Item' THEN LineAmount END) AS ExtraItemCharges,
               SUM(CASE WHEN LineType = 'Discount'   THEN LineAmount END) AS Discounts,
               SUM(LineAmount) AS BillTotal
        FROM BILL_LINE WHERE BillID = b.BillID) l
OUTER APPLY (
        SELECT SUM(CASE WHEN PaymentType = 'Payment' THEN PaymentAmount END) AS PaymentsReceived,
               SUM(CASE WHEN PaymentType = 'Refund'  THEN PaymentAmount END) AS Refunds
        FROM PAYMENT WHERE BillID = b.BillID) p
WHERE b.ReservationID = @ReservationID;
GO


/* =========================================================
   M5-Q2 (ii) Checked-out reservations that still have an outstanding balance.
   Default seed: reservation 5, balance 355.00
   ========================================================= */
SELECT r.ReservationID,
       CONCAT(g.FirstName, ' ', g.LastName) AS GuestName,
       h.HotelName,
       x.BillTotal,
       x.NetPaid,
       x.BillTotal - x.NetPaid AS OutstandingBalance
FROM RESERVATION r
JOIN GUEST g ON g.GuestID = r.GuestID
JOIN HOTEL h ON h.HotelID = r.HotelID
JOIN BILL b ON b.ReservationID = r.ReservationID
CROSS APPLY (
        SELECT ISNULL((SELECT SUM(LineAmount) FROM BILL_LINE WHERE BillID = b.BillID), 0) AS BillTotal,
               ISNULL((SELECT SUM(CASE WHEN PaymentType = 'Refund' THEN -PaymentAmount ELSE PaymentAmount END)
                       FROM PAYMENT WHERE BillID = b.BillID), 0) AS NetPaid) x
WHERE r.ReservationStatus = 'Checked Out'
  AND x.BillTotal - x.NetPaid > 0
ORDER BY OutstandingBalance DESC;
GO


/* =========================================================
   M5-Q3 (iii) Rooms currently under maintenance.
   "Currently" = started and not yet completed (ActualCompletionDate IS NULL).
   OverdueDays shows how long past the expected completion date the work is.
   Default seed (2026-12-30): GSHG Kuala Lumpur room 301 and GSHG Singapore room 404 (35 days overdue)
   ========================================================= */
SELECT h.HotelName,
       rm.RoomNumber,
       m.MaintenanceStartDate,
       m.ExpectedCompletionDate,
       m.MaintenanceReason,
       CASE WHEN m.ExpectedCompletionDate < SYSDATETIME()
            THEN DATEDIFF(DAY, m.ExpectedCompletionDate, SYSDATETIME()) ELSE 0 END AS OverdueDays
FROM ROOM_MAINTENANCE m
JOIN ROOM rm ON rm.RoomID = m.RoomID
JOIN HOTEL h ON h.HotelID = rm.HotelID
WHERE m.ActualCompletionDate IS NULL
  AND m.MaintenanceStartDate <= SYSDATETIME()
ORDER BY h.HotelName, rm.RoomNumber;
GO


/* =========================================================
   M5-Q4 (iv) Rooms with no completed stays in a date range.
   A completed stay = a room line on a Checked Out reservation whose scheduled stay
   [CheckInDate, CheckOutDate) overlaps [@StartDate, @EndDate + 1 day).
   Default: 2026-10-01 to 2026-12-31
   ========================================================= */
DECLARE @StartDate DATE = '2026-10-01';
DECLARE @EndDate DATE = '2026-12-31';

SELECT h.HotelName, rm.RoomNumber, rc.CategoryName
FROM ROOM rm
JOIN HOTEL h ON h.HotelID = rm.HotelID
JOIN ROOM_CATEGORY rc ON rc.RoomCategoryID = rm.RoomCategoryID
WHERE NOT EXISTS (
        SELECT 1
        FROM RESERVATION_ROOM rr
        JOIN RESERVATION r ON r.ReservationID = rr.ReservationID
        WHERE rr.RoomID = rm.RoomID
          AND r.ReservationStatus = 'Checked Out'
          AND rr.CheckInDate  < DATEADD(DAY, 1, @EndDate)
          AND rr.CheckOutDate > @StartDate)
ORDER BY h.HotelName, rm.RoomNumber;
GO


/* =========================================================
   M5-Q5 (v) Total payments received by hotel and payment method in a month,
   with hotel subtotals and a grand total (ROLLUP).
   Shows payments, refunds and the net amount.
   Default: October 2026
   ========================================================= */
DECLARE @Year INT = 2026;
DECLARE @Month INT = 10;
DECLARE @MonthStart DATE = DATEFROMPARTS(@Year, @Month, 1);

SELECT CASE WHEN GROUPING(h.HotelID) = 1 THEN '== GRAND TOTAL ==' ELSE MAX(h.HotelName) END AS HotelName,
       CASE WHEN GROUPING(h.HotelID) = 1 THEN ''
            WHEN GROUPING(p.PaymentMethod) = 1 THEN 'Hotel subtotal'
            ELSE p.PaymentMethod END AS PaymentMethod,
       SUM(CASE WHEN p.PaymentType = 'Payment' THEN p.PaymentAmount ELSE 0 END) AS PaymentsReceived,
       SUM(CASE WHEN p.PaymentType = 'Refund'  THEN p.PaymentAmount ELSE 0 END) AS Refunds,
       SUM(CASE WHEN p.PaymentType = 'Refund'  THEN -p.PaymentAmount ELSE p.PaymentAmount END) AS NetReceived
FROM PAYMENT p
JOIN BILL b ON b.BillID = p.BillID
JOIN RESERVATION r ON r.ReservationID = b.ReservationID
JOIN HOTEL h ON h.HotelID = r.HotelID
WHERE p.PaymentDate >= @MonthStart
  AND p.PaymentDate <  DATEADD(MONTH, 1, @MonthStart)
GROUP BY ROLLUP (h.HotelID, p.PaymentMethod)
ORDER BY GROUPING(h.HotelID), MAX(h.HotelName), GROUPING(p.PaymentMethod), p.PaymentMethod;
GO


/* =========================================================
   M5-Q6 (vi) Hotel with the highest revenue from completed stays in a quarter.
   Revenue = bill total (rooms + services + extras - discounts) of Checked Out reservations
   whose check-out date falls in the quarter. Ties are kept.
   CompletedStays counts Checked Out reservations (one bill per reservation), not individual rooms.
   Default: 2026 Q4 -> Kuala Lumpur (1430.00), ahead of Jakarta (860.00),
            Singapore (805.00) and Bangkok (804.00)
   ========================================================= */
DECLARE @Year INT = 2026;
DECLARE @Quarter INT = 4;
DECLARE @QuarterStart DATE = DATEFROMPARTS(@Year, (@Quarter - 1) * 3 + 1, 1);
DECLARE @QuarterEnd DATE = DATEADD(MONTH, 3, @QuarterStart);

;WITH Completed AS (
    SELECT r.ReservationID, r.HotelID, MAX(rr.CheckOutDate) AS CheckOutDate
    FROM RESERVATION r
    JOIN RESERVATION_ROOM rr ON rr.ReservationID = r.ReservationID
    WHERE r.ReservationStatus = 'Checked Out'
    GROUP BY r.ReservationID, r.HotelID
)
SELECT TOP (1) WITH TIES
       h.HotelName,
       COUNT(*) AS CompletedStays,
       SUM(t.BillTotal) AS Revenue
FROM Completed c
JOIN HOTEL h ON h.HotelID = c.HotelID
JOIN BILL b ON b.ReservationID = c.ReservationID
CROSS APPLY (SELECT SUM(LineAmount) AS BillTotal FROM BILL_LINE WHERE BillID = b.BillID) t
WHERE c.CheckOutDate >= @QuarterStart
  AND c.CheckOutDate <  @QuarterEnd
GROUP BY h.HotelID, h.HotelName
ORDER BY SUM(t.BillTotal) DESC;
GO


/* =========================================================
   M5-Q7 (vii) EXTRA: maintenance downtime per hotel.
   Number of maintenance jobs, rooms affected, total planned/actual downtime in days,
   longest job and jobs still open past their expected completion date.
   Downtime uses the actual completion when known, otherwise the expected completion.
   ========================================================= */
SELECT h.HotelName,
       COUNT(*) AS MaintenanceJobs,
       COUNT(DISTINCT m.RoomID) AS RoomsAffected,
       CAST(SUM(DATEDIFF(HOUR, m.MaintenanceStartDate, ISNULL(m.ActualCompletionDate, m.ExpectedCompletionDate))) / 24.0 AS DECIMAL(10,1)) AS TotalDowntimeDays,
       CAST(MAX(DATEDIFF(HOUR, m.MaintenanceStartDate, ISNULL(m.ActualCompletionDate, m.ExpectedCompletionDate))) / 24.0 AS DECIMAL(10,1)) AS LongestJobDays,
       SUM(CASE WHEN m.ActualCompletionDate IS NULL AND m.ExpectedCompletionDate < SYSDATETIME() THEN 1 ELSE 0 END) AS OpenAndOverdueJobs
FROM ROOM_MAINTENANCE m
JOIN ROOM rm ON rm.RoomID = m.RoomID
JOIN HOTEL h ON h.HotelID = rm.HotelID
GROUP BY h.HotelName
ORDER BY TotalDowntimeDays DESC;
GO
