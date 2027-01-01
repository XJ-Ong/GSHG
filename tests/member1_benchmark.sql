/*
 Member      : Member 1
 Item        : Index benchmark (optional, NOT part of the build)
 Purpose     : Measure how many pages SQL Server reads with and without Member 1's filtered composite indexes
 Approach    : The seed data fits on one or two pages per table, so no index can show a difference there.
               This script builds a separate database, GSHG_BENCH, with 20 hotels, 2,000 rooms and 200,000
               reservations over three years. It runs M1-Q1, the overlap check of the trigger, M1-Q2 and M1-Q5
               three times: with no index, with the same indexes but no filter, and with the filtered indexes.
 How to read : Result 1 = pages read by each query in the three runs. Result 2 = size of each index with and without filter.
               A page is 8 KB. Fewer pages read means less work for the same answer.
               M1-Q5 improves least: about 16,800 of its pages are a work table that SQL Server builds to count
               distinct reservations for the subtotals, and no index removes that part.
 Depends on  : nothing in GSHG. The login needs permission to create a database.
 Note        : It never touches the GSHG database. Run the last line by hand to delete GSHG_BENCH afterwards.
*/

USE master;
GO
IF DB_ID('GSHG_BENCH') IS NOT NULL
BEGIN
    ALTER DATABASE GSHG_BENCH SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE GSHG_BENCH;
END
GO
CREATE DATABASE GSHG_BENCH;
GO
ALTER DATABASE GSHG_BENCH SET RECOVERY SIMPLE;
GO
USE GSHG_BENCH;
GO
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

/* ---------- 1. Same tables as schema/create_tables.sql (only the ones these queries read) ---------- */
CREATE TABLE HOTEL (HotelID INT PRIMARY KEY, HotelName VARCHAR(100) NOT NULL);
CREATE TABLE ROOM_CATEGORY (RoomCategoryID INT PRIMARY KEY, CategoryName VARCHAR(50) NOT NULL);
CREATE TABLE ROOM (
    RoomID INT PRIMARY KEY, HotelID INT NOT NULL REFERENCES HOTEL, RoomCategoryID INT NOT NULL REFERENCES ROOM_CATEGORY,
    RoomNumber VARCHAR(20) NOT NULL, FloorNumber INT, IsAccessible BIT NOT NULL,
    CONSTRAINT UQ_ROOM_HOTEL_ROOMNUMBER UNIQUE (HotelID, RoomNumber));
CREATE TABLE GUEST (
    GuestID INT PRIMARY KEY, FirstName VARCHAR(100) NOT NULL, LastName VARCHAR(100) NOT NULL, DateOfBirth DATE,
    Phone VARCHAR(20), Email VARCHAR(100), PassportNo VARCHAR(50));
CREATE TABLE RESERVATION (
    ReservationID INT PRIMARY KEY, GuestID INT NOT NULL REFERENCES GUEST, HotelID INT NOT NULL REFERENCES HOTEL,
    RatePlanID INT NOT NULL, ReservationDate DATETIME2 NOT NULL, ReservationStatus VARCHAR(20) NOT NULL);
CREATE TABLE RESERVATION_ROOM (
    ReservationRoomID INT PRIMARY KEY, ReservationID INT NOT NULL REFERENCES RESERVATION, RoomID INT NULL REFERENCES ROOM,
    RoomCategoryID INT NOT NULL REFERENCES ROOM_CATEGORY, CheckInDate DATE NOT NULL, CheckOutDate DATE NOT NULL,
    ActualCheckIn DATETIME2 NULL, ActualCheckOut DATETIME2 NULL, RoomCharge DECIMAL(10,2) NOT NULL,
    RequiresAccessibleRoom BIT NOT NULL);
CREATE TABLE ROOM_MAINTENANCE (
    MaintenanceID INT IDENTITY PRIMARY KEY, RoomID INT NOT NULL REFERENCES ROOM, MaintenanceStartDate DATETIME2 NOT NULL,
    ExpectedCompletionDate DATETIME2 NOT NULL, ActualCompletionDate DATETIME2 NULL);
GO

/* ---------- 2. Generated data: 100 stays per room, 11 days apart, so no two stays overlap ---------- */
DROP TABLE IF EXISTS #n, #stays;      -- left over if the script was already run in this window
SELECT TOP (200000) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS n
INTO #n FROM sys.all_columns a CROSS JOIN sys.all_columns b;

INSERT INTO HOTEL SELECT n + 1, CONCAT('Hotel ', RIGHT(CONCAT('0', n + 1), 2)) FROM #n WHERE n < 20;
INSERT INTO ROOM_CATEGORY VALUES (1, 'Standard'), (2, 'Deluxe'), (3, 'Family'), (4, 'Suite');
INSERT INTO ROOM
SELECT n + 1, n / 100 + 1,
       CASE WHEN n % 10 < 5 THEN 1 WHEN n % 10 < 8 THEN 2 WHEN n % 10 = 8 THEN 3 ELSE 4 END,
       CAST(101 + n % 100 AS VARCHAR(20)), n % 100 / 10 + 1, CASE WHEN n % 20 = 0 THEN 1 ELSE 0 END
FROM #n WHERE n < 2000;
INSERT INTO GUEST
SELECT n + 1, CONCAT('First', n), CONCAT('Last', n), '1990-01-01', '+6012-000-0000', CONCAT('guest', n, '@example.com'), CONCAT('P', n)
FROM #n WHERE n < 50000;

-- "Today" is fixed at 2026-12-31 so that the script gives the same data every time
SELECT ROW_NUMBER() OVER (ORDER BY s.CheckIn, s.RoomID) AS ID, s.*,
       CASE WHEN (s.RoomID * 7 + s.k) % 10 = 0        THEN 'Cancelled'
            WHEN s.CheckOut <= '2026-12-31'           THEN 'Checked Out'
            WHEN s.CheckIn  <= '2026-12-31'           THEN 'Checked In'
            WHEN (s.RoomID + s.k) % 5 = 0             THEN 'Pending'
            ELSE 'Confirmed' END AS Status
INTO #stays
FROM (SELECT rm.RoomID, rm.HotelID, rm.RoomCategoryID, #n.n AS k,
             DATEADD(DAY, #n.n * 11 + rm.RoomID % 7, CAST('2024-03-01' AS DATE)) AS CheckIn,
             DATEADD(DAY, #n.n * 11 + rm.RoomID % 7 + 1 + (rm.RoomID + #n.n) % 5, CAST('2024-03-01' AS DATE)) AS CheckOut
      FROM ROOM rm JOIN #n ON #n.n < 100) s;

INSERT INTO RESERVATION
SELECT ID, ID % 50000 + 1, HotelID, 1, DATEADD(DAY, -(ID % 60), CAST(CheckIn AS DATETIME2)), Status FROM #stays;
INSERT INTO RESERVATION_ROOM
SELECT ID, ID,
       CASE WHEN CheckIn > '2026-12-31' AND ID % 10 < 3 THEN NULL ELSE RoomID END,     -- some future bookings have no room yet
       RoomCategoryID, CheckIn, CheckOut,
       CASE WHEN Status IN ('Checked In', 'Checked Out') THEN DATEADD(HOUR, 14, CAST(CheckIn  AS DATETIME2)) END,
       CASE WHEN Status = 'Checked Out'                  THEN DATEADD(HOUR, 11, CAST(CheckOut AS DATETIME2)) END,
       200.00, 0
FROM #stays;
INSERT INTO ROOM_MAINTENANCE (RoomID, MaintenanceStartDate, ExpectedCompletionDate, ActualCompletionDate)
SELECT RoomID, DATEADD(DAY, RoomID % 900, '2024-03-08'), DATEADD(DAY, RoomID % 900 + 1, '2024-03-08'), DATEADD(DAY, RoomID % 900 + 1, '2024-03-08')
FROM ROOM;
DROP TABLE #n, #stays;
GO
CREATE TABLE BenchSize (Version VARCHAR(10), IndexName SYSNAME, RowsInIndex BIGINT, Pages BIGINT);
CREATE TABLE BenchResult (Phase VARCHAR(10), QueryNo INT, QueryName VARCHAR(60), PagesRead BIGINT);
GO

/* ---------- 3. The queries, saved as a procedure so that both runs use exactly the same text ---------- */
CREATE OR ALTER PROCEDURE RunBenchmark @Phase VARCHAR(10)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @HotelID INT = 7, @CategoryName VARCHAR(50) = 'Standard', @RoomID INT = 651,
            @CheckIn DATE = '2027-01-15', @CheckOut DATE = '2027-01-18',
            @start BIGINT, @i INT, @s VARCHAR(250), @d1 DATE, @d2 DATE;

    -- M1-Q1 Available rooms
    SELECT @start = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT @i = rm.RoomID, @s = CONCAT(h.HotelName, rm.RoomNumber, rc.CategoryName)
    FROM ROOM rm
    JOIN HOTEL h ON h.HotelID = rm.HotelID
    JOIN ROOM_CATEGORY rc ON rc.RoomCategoryID = rm.RoomCategoryID
    WHERE rm.HotelID = @HotelID
      AND rc.CategoryName = @CategoryName
      AND @CheckOut > @CheckIn
      AND NOT EXISTS (
            SELECT 1
            FROM RESERVATION_ROOM rr
            JOIN RESERVATION r ON r.ReservationID = rr.ReservationID
            WHERE rr.RoomID = rm.RoomID
              AND r.ReservationStatus <> 'Cancelled'
              AND rr.CheckInDate < @CheckOut
              AND ISNULL(CAST(rr.ActualCheckOut AS DATE), rr.CheckOutDate) > @CheckIn)
      AND NOT EXISTS (
            SELECT 1
            FROM ROOM_MAINTENANCE m
            WHERE m.RoomID = rm.RoomID
              AND m.MaintenanceStartDate < CAST(@CheckOut AS DATETIME2)
              AND (   m.ActualCompletionDate > CAST(@CheckIn AS DATETIME2)
                   OR (m.ActualCompletionDate IS NULL
                       AND (   m.ExpectedCompletionDate > CAST(@CheckIn AS DATETIME2)
                            OR m.ExpectedCompletionDate < SYSDATETIME()))))
    ORDER BY rm.RoomNumber;
    INSERT INTO BenchResult SELECT @Phase, 1, 'M1-Q1 Available rooms (one hotel, one category)', logical_reads - @start FROM sys.dm_exec_requests WHERE session_id = @@SPID;

    -- The overlap check that trg_ValidateRoomAssignment runs for one room
    SELECT @start = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT @i = COUNT(*)
    FROM RESERVATION_ROOM o
    JOIN RESERVATION ro ON ro.ReservationID = o.ReservationID
    WHERE o.RoomID = @RoomID
      AND ro.ReservationStatus <> 'Cancelled'
      AND o.CheckInDate < @CheckOut
      AND ISNULL(CAST(o.ActualCheckOut AS DATE), o.CheckOutDate) > @CheckIn;
    INSERT INTO BenchResult SELECT @Phase, 2, 'Trigger overlap check (one room)', logical_reads - @start FROM sys.dm_exec_requests WHERE session_id = @@SPID;

    -- M1-Q2 Confirmed reservations at a hotel
    SELECT @start = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT @i = r.ReservationID, @s = CONCAT(g.FirstName, ' ', g.LastName, rc.CategoryName), @d1 = rr.CheckInDate, @d2 = rr.CheckOutDate
    FROM RESERVATION r
    JOIN GUEST g ON g.GuestID = r.GuestID
    JOIN RESERVATION_ROOM rr ON rr.ReservationID = r.ReservationID
    JOIN ROOM_CATEGORY rc ON rc.RoomCategoryID = rr.RoomCategoryID
    WHERE r.HotelID = @HotelID
      AND r.ReservationStatus = 'Confirmed'
      AND rr.ActualCheckOut IS NULL
    ORDER BY rr.CheckInDate, r.ReservationID;
    INSERT INTO BenchResult SELECT @Phase, 3, 'M1-Q2 Confirmed reservations at a hotel', logical_reads - @start FROM sys.dm_exec_requests WHERE session_id = @@SPID;

    -- M1-Q5 Confirmed reservations by hotel and category (ROLLUP)
    SELECT @start = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SELECT @s = CONCAT(h.HotelName, rc.CategoryName), @i = COUNT(DISTINCT r.ReservationID)
    FROM RESERVATION r
    JOIN HOTEL h ON h.HotelID = r.HotelID
    JOIN RESERVATION_ROOM rr ON rr.ReservationID = r.ReservationID
    JOIN ROOM_CATEGORY rc ON rc.RoomCategoryID = rr.RoomCategoryID
    WHERE r.ReservationStatus = 'Confirmed'
      AND rr.ActualCheckOut IS NULL
    GROUP BY ROLLUP ((h.HotelID, h.HotelName), rc.CategoryName)
    ORDER BY GROUPING(h.HotelID), h.HotelName, h.HotelID, GROUPING(rc.CategoryName), rc.CategoryName;
    INSERT INTO BenchResult SELECT @Phase, 4, 'M1-Q5 Confirmed by hotel and category (ROLLUP)', logical_reads - @start FROM sys.dm_exec_requests WHERE session_id = @@SPID;
END;
GO

/* ---------- 4. Run without the indexes (first call warms up and is not kept) ---------- */
EXEC RunBenchmark 'warm-up';
EXEC RunBenchmark 'before';
GO

/* ---------- 5a. The same indexes WITHOUT a filter (the status must then be stored in the second one) ---------- */
CREATE NONCLUSTERED INDEX IX_RESERVATION_ROOM_Room_StayDates
ON RESERVATION_ROOM (RoomID, CheckInDate, CheckOutDate) INCLUDE (ReservationID, ActualCheckOut);
CREATE NONCLUSTERED INDEX IX_RESERVATION_Hotel_Confirmed
ON RESERVATION (HotelID, ReservationID) INCLUDE (GuestID, ReservationStatus);
CREATE NONCLUSTERED INDEX IX_RESERVATION_ROOM_Open_Reservation
ON RESERVATION_ROOM (ReservationID, RoomCategoryID) INCLUDE (CheckInDate, CheckOutDate, ActualCheckOut);
GO
EXEC RunBenchmark 'warm-up';
EXEC RunBenchmark 'plain';
INSERT INTO BenchSize
SELECT 'plain', i.name, p.row_count, p.used_page_count
FROM sys.indexes i JOIN sys.dm_db_partition_stats p ON p.object_id = i.object_id AND p.index_id = i.index_id
WHERE i.name LIKE 'IX[_]RESERVATION%';
DROP INDEX IX_RESERVATION_ROOM_Room_StayDates   ON RESERVATION_ROOM;
DROP INDEX IX_RESERVATION_ROOM_Open_Reservation ON RESERVATION_ROOM;
DROP INDEX IX_RESERVATION_Hotel_Confirmed       ON RESERVATION;
GO

/* ---------- 5b. The filtered indexes of optimisation/member1_optimisation.sql ---------- */
CREATE NONCLUSTERED INDEX IX_RESERVATION_ROOM_Room_StayDates
ON RESERVATION_ROOM (RoomID, CheckInDate, CheckOutDate) INCLUDE (ReservationID, ActualCheckOut) WHERE RoomID IS NOT NULL;
CREATE NONCLUSTERED INDEX IX_RESERVATION_Hotel_Confirmed
ON RESERVATION (HotelID, ReservationID) INCLUDE (GuestID) WHERE ReservationStatus = 'Confirmed';
CREATE NONCLUSTERED INDEX IX_RESERVATION_ROOM_Open_Reservation
ON RESERVATION_ROOM (ReservationID, RoomCategoryID) INCLUDE (CheckInDate, CheckOutDate, ActualCheckOut) WHERE ActualCheckOut IS NULL;
GO
EXEC RunBenchmark 'warm-up';
EXEC RunBenchmark 'after';
INSERT INTO BenchSize
SELECT 'filtered', i.name, p.row_count, p.used_page_count
FROM sys.indexes i JOIN sys.dm_db_partition_stats p ON p.object_id = i.object_id AND p.index_id = i.index_id
WHERE i.name LIKE 'IX[_]RESERVATION%';
GO

/* ---------- 6. Results ---------- */
SELECT b.QueryName, b.PagesRead AS NoIndex, c.PagesRead AS IndexWithoutFilter, a.PagesRead AS FilteredIndex,
       CAST(100.0 * (b.PagesRead - a.PagesRead) / NULLIF(b.PagesRead, 0) AS DECIMAL(5,1)) AS ReductionPercent
FROM BenchResult b
JOIN BenchResult c ON c.QueryNo = b.QueryNo AND c.Phase = 'plain'
JOIN BenchResult a ON a.QueryNo = b.QueryNo AND a.Phase = 'after'
WHERE b.Phase = 'before'
ORDER BY b.QueryNo;

SELECT f.IndexName, p.RowsInIndex AS RowsWithoutFilter, f.RowsInIndex AS RowsWithFilter,
       p.Pages AS PagesWithoutFilter, f.Pages AS PagesWithFilter
FROM BenchSize f
JOIN BenchSize p ON p.IndexName = f.IndexName AND p.Version = 'plain'
WHERE f.Version = 'filtered'
ORDER BY f.Pages;
GO

-- Run this line by hand when the benchmark is no longer needed:
-- USE master; DROP DATABASE GSHG_BENCH;
