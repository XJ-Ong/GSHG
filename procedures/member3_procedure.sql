/*
 Member      : Member 3
 Item        : Stored Procedure
 Purpose     : Generate the nightly rates for a hotel and room category over a date range
 Business rule supported : "Room rates vary by hotel, room category, and stay date"
 Approach    : sp_GenerateRoomRates inserts one ROOM_RATE row per date between @StartDate and @EndDate
               (inclusive). Friday and Saturday nights use @WeekendRate, other nights use @WeekdayRate.
               Dates that already have a rate are skipped, so the procedure can be re-run safely.
               It returns the number of rates created.
 Justification : Without it, someone would insert hundreds of rows by hand. One validated call keeps prices
                 consistent and respects UQ_ROOM_RATE (one rate per hotel, category and date).
 Depends on  : HOTEL, ROOM_CATEGORY, ROOM_RATE
*/

USE GSHG;
GO

CREATE OR ALTER PROCEDURE sp_GenerateRoomRates
    @HotelID INT,
    @RoomCategoryID INT,
    @StartDate DATE,
    @EndDate DATE,
    @WeekdayRate DECIMAL(10,2),
    @WeekendRate DECIMAL(10,2) = NULL      -- NULL = same as weekday
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM HOTEL WHERE HotelID = @HotelID)
            THROW 53001, 'Invalid HotelID: hotel does not exist.', 1;
        IF NOT EXISTS (SELECT 1 FROM ROOM_CATEGORY WHERE RoomCategoryID = @RoomCategoryID)
            THROW 53002, 'Invalid RoomCategoryID: room category does not exist.', 1;
        IF @EndDate < @StartDate
            THROW 53003, 'EndDate must be on or after StartDate.', 1;
        IF DATEDIFF(DAY, @StartDate, @EndDate) > 365
            THROW 53004, 'Date range is limited to 366 days per call.', 1;
        IF @WeekdayRate <= 0 OR (@WeekendRate IS NOT NULL AND @WeekendRate <= 0)
            THROW 53005, 'Rates must be greater than zero.', 1;

        SET @WeekendRate = ISNULL(@WeekendRate, @WeekdayRate);

        BEGIN TRANSACTION;

        ;WITH Dates AS (
            SELECT @StartDate AS RateDate
            UNION ALL
            SELECT DATEADD(DAY, 1, RateDate) FROM Dates WHERE RateDate < @EndDate
        )
        INSERT INTO ROOM_RATE (HotelID, RoomCategoryID, RateDate, NightlyRate)
        SELECT @HotelID, @RoomCategoryID, d.RateDate,
               -- 1900-01-01 is a Monday, so the remainder is 0 = Mon ... 4 = Fri, 5 = Sat, 6 = Sun
               CASE WHEN DATEDIFF(DAY, '19000101', d.RateDate) % 7 IN (4, 5) THEN @WeekendRate ELSE @WeekdayRate END
        FROM Dates d
        WHERE NOT EXISTS (
            SELECT 1 FROM ROOM_RATE rt
            WHERE rt.HotelID = @HotelID AND rt.RoomCategoryID = @RoomCategoryID AND rt.RateDate = d.RateDate)
        OPTION (MAXRECURSION 400);

        DECLARE @Created INT = @@ROWCOUNT;

        COMMIT TRANSACTION;

        SELECT @HotelID AS HotelID, @RoomCategoryID AS RoomCategoryID,
               @StartDate AS StartDate, @EndDate AS EndDate,
               @Created AS RatesCreated,
               (DATEDIFF(DAY, @StartDate, @EndDate) + 1) - @Created AS DatesSkippedAlreadyPriced;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO
