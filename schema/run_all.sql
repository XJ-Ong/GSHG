/*
  GSHG - Full Database Build (single script)

  HOW TO RUN
  ----------
  Open this file in SSMS, connect to your local SQL Server instance and 
  execute the whole file. Do NOT enable SQLCMD mode; all scripts are inlined.

  Re-runnable: if GSHG already exists it is dropped and recreated, so there are
  never duplicate rows, duplicate constraints or name-collision errors. Any open
  connections to GSHG are closed by the DROP. Do not run while someone else is
  actively using the database.

  Run order (matches README.md):
    schema -> constraints -> procedures -> triggers -> data -> optimisation

  Intentionally excluded (run separately when needed):
    queries/  - the 7 queries per member
    tests/    - optional verification scripts, run after the seed data
*/

USE master;
GO

IF DB_ID('GSHG') IS NOT NULL
BEGIN
    ALTER DATABASE GSHG SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE GSHG;
END
GO

/* ==================== schema/create_database.sql ==================== */
CREATE DATABASE GSHG;
GO

USE GSHG;
GO
/* ==================== schema/create_tables.sql ==================== */
USE GSHG;
GO


-- 1. HOTEL
CREATE TABLE HOTEL (
    HotelID INT IDENTITY(1,1) PRIMARY KEY,
    HotelName VARCHAR(100) NOT NULL,
    Address VARCHAR(255) NOT NULL,
    City VARCHAR(100) NOT NULL,
    Country VARCHAR(100) NOT NULL,
    Phone VARCHAR(20),
    Email VARCHAR(100),
    CheckInTime TIME NOT NULL,            -- ADDED: standard check-in time (48-hour rule, R17)
    CheckInDeadlineTime TIME NOT NULL     -- ADDED: arrival after this = no-show (R18)
);
GO


-- 2. ROOM_CATEGORY
CREATE TABLE ROOM_CATEGORY (
    RoomCategoryID INT IDENTITY(1,1) PRIMARY KEY,
    CategoryName VARCHAR(50) NOT NULL,
    MaxOccupancy INT NOT NULL,
    Description VARCHAR(255)
);
GO


-- 3. ROOM
CREATE TABLE ROOM (
    RoomID INT IDENTITY(1,1) PRIMARY KEY,
    HotelID INT NOT NULL,
    RoomCategoryID INT NOT NULL,
    RoomNumber VARCHAR(20) NOT NULL,
    FloorNumber INT,
    IsAccessible BIT NOT NULL DEFAULT 0,

    CONSTRAINT FK_ROOM_HOTEL
        FOREIGN KEY (HotelID) REFERENCES HOTEL(HotelID),

    CONSTRAINT FK_ROOM_ROOM_CATEGORY
        FOREIGN KEY (RoomCategoryID)
        REFERENCES ROOM_CATEGORY(RoomCategoryID),

    CONSTRAINT UQ_ROOM_HOTEL_ROOMNUMBER
        UNIQUE (HotelID, RoomNumber)
);
GO


-- 4. ROOM_RATE
CREATE TABLE ROOM_RATE (
    RoomRateID INT IDENTITY(1,1) PRIMARY KEY,
    HotelID INT NOT NULL,
    RoomCategoryID INT NOT NULL,
    RateDate DATE NOT NULL,
    NightlyRate DECIMAL(10,2) NOT NULL,

    CONSTRAINT FK_ROOM_RATE_HOTEL
        FOREIGN KEY (HotelID) REFERENCES HOTEL(HotelID),

    CONSTRAINT FK_ROOM_RATE_ROOM_CATEGORY
        FOREIGN KEY (RoomCategoryID)
        REFERENCES ROOM_CATEGORY(RoomCategoryID),

    CONSTRAINT UQ_ROOM_RATE
        UNIQUE (HotelID, RoomCategoryID, RateDate)
);
GO


-- 5. GUEST
CREATE TABLE GUEST (
    GuestID INT IDENTITY(1,1) PRIMARY KEY,
    FirstName VARCHAR(100) NOT NULL,
    LastName VARCHAR(100) NOT NULL,
    DateOfBirth DATE,
    Phone VARCHAR(20),
    Email VARCHAR(100),
    PassportNo VARCHAR(50)
);
GO


-- 6. RATE_PLAN
CREATE TABLE RATE_PLAN (
    RatePlanID INT IDENTITY(1,1) PRIMARY KEY,
    RatePlanName VARCHAR(100) NOT NULL,
    CancellationHours INT NOT NULL,
    CancellationChargeRule VARCHAR(100) NOT NULL,
    NoShowChargeRule VARCHAR(100) NOT NULL,
    NoShowCharge DECIMAL(10,2)
);
GO


-- 7. RESERVATION
-- ReservationStatus values: Pending, Confirmed, Checked In, Checked Out, Cancelled
-- (a no-show is a Cancelled reservation that has a NO_SHOW row)
CREATE TABLE RESERVATION (
    ReservationID INT IDENTITY(1,1) PRIMARY KEY,
    GuestID INT NOT NULL,
    HotelID INT NOT NULL,
    RatePlanID INT NOT NULL,
    ReservationDate DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    ReservationStatus VARCHAR(20) NOT NULL,

    CONSTRAINT FK_RESERVATION_GUEST
        FOREIGN KEY (GuestID) REFERENCES GUEST(GuestID),

    CONSTRAINT FK_RESERVATION_HOTEL
        FOREIGN KEY (HotelID) REFERENCES HOTEL(HotelID),

    CONSTRAINT FK_RESERVATION_RATE_PLAN
        FOREIGN KEY (RatePlanID) REFERENCES RATE_PLAN(RatePlanID)
);
GO


-- 8. RESERVATION_ROOM
CREATE TABLE RESERVATION_ROOM (
    ReservationRoomID INT IDENTITY(1,1) PRIMARY KEY,
    ReservationID INT NOT NULL,
    RoomID INT NULL,                       -- NULL until a physical room is assigned
    RoomCategoryID INT NOT NULL,           -- category booked
    CheckInDate DATE NOT NULL,
    CheckOutDate DATE NOT NULL,
    ActualCheckIn DATETIME2 NULL,
    ActualCheckOut DATETIME2 NULL,
    RoomCharge DECIMAL(10,2) NOT NULL,     -- price snapshot (Section 9)
    -- REMOVED: ExtraBedRequired, BabyCotRequired (recorded in RESERVATION_ROOM_EXTRA)
    RequiresAccessibleRoom BIT NOT NULL DEFAULT 0,

    CONSTRAINT FK_RESERVATION_ROOM_RESERVATION
        FOREIGN KEY (ReservationID)
        REFERENCES RESERVATION(ReservationID),

    CONSTRAINT FK_RESERVATION_ROOM_ROOM
        FOREIGN KEY (RoomID) REFERENCES ROOM(RoomID),

    CONSTRAINT FK_RESERVATION_ROOM_CATEGORY
        FOREIGN KEY (RoomCategoryID)
        REFERENCES ROOM_CATEGORY(RoomCategoryID)
);
GO


-- 9. ROOM_OCCUPANT
-- REMOVED: GuestType. Age band depends on date of birth and stay date,
-- so it is derived in queries/views instead of stored (3NF).
CREATE TABLE ROOM_OCCUPANT (
    RoomOccupantID INT IDENTITY(1,1) PRIMARY KEY,
    ReservationRoomID INT NOT NULL,
    GuestID INT NOT NULL,

    CONSTRAINT FK_ROOM_OCCUPANT_RESERVATION_ROOM
        FOREIGN KEY (ReservationRoomID)
        REFERENCES RESERVATION_ROOM(ReservationRoomID),

    CONSTRAINT FK_ROOM_OCCUPANT_GUEST
        FOREIGN KEY (GuestID) REFERENCES GUEST(GuestID),

    CONSTRAINT UQ_ROOM_OCCUPANT                     -- ADDED
        UNIQUE (ReservationRoomID, GuestID)
);
GO


-- 10. RESERVATION_CHANGE
CREATE TABLE RESERVATION_CHANGE (
    ChangeID INT IDENTITY(1,1) PRIMARY KEY,
    ReservationRoomID INT NOT NULL,
    ChangeDate DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    OriginalCheckInDate DATE NOT NULL,
    OriginalCheckOutDate DATE NOT NULL,
    NewCheckInDate DATE NOT NULL,
    NewCheckOutDate DATE NOT NULL,
    OriginalRoomCategoryID INT NULL,
    NewRoomCategoryID INT NULL,
    PriceDifference DECIMAL(10,2) NOT NULL DEFAULT 0,

    CONSTRAINT FK_RESERVATION_CHANGE_RESERVATION_ROOM
        FOREIGN KEY (ReservationRoomID)
        REFERENCES RESERVATION_ROOM(ReservationRoomID),

    CONSTRAINT FK_RESERVATION_CHANGE_ORIGINAL_CATEGORY
        FOREIGN KEY (OriginalRoomCategoryID)
        REFERENCES ROOM_CATEGORY(RoomCategoryID),

    CONSTRAINT FK_RESERVATION_CHANGE_NEW_CATEGORY
        FOREIGN KEY (NewRoomCategoryID)
        REFERENCES ROOM_CATEGORY(RoomCategoryID)
);
GO


-- 11. CANCELLATION
CREATE TABLE CANCELLATION (
    CancellationID INT IDENTITY(1,1) PRIMARY KEY,
    ReservationID INT NOT NULL,
    CancellationDate DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    CancellationReason VARCHAR(255),
    CancellationCharge DECIMAL(10,2) NOT NULL DEFAULT 0,

    CONSTRAINT FK_CANCELLATION_RESERVATION
        FOREIGN KEY (ReservationID)
        REFERENCES RESERVATION(ReservationID),

    CONSTRAINT UQ_CANCELLATION_RESERVATION
        UNIQUE (ReservationID)
);
GO


-- 12. NO_SHOW
-- CHANGED: now linked to the reservation (was ReservationRoomID). A no-show is
-- a reservation-level event, so a two-room reservation is counted once.
CREATE TABLE NO_SHOW (
    NoShowID INT IDENTITY(1,1) PRIMARY KEY,
    ReservationID INT NOT NULL,
    NoShowDate DATETIME2 NOT NULL,
    NoShowCharge DECIMAL(10,2) NOT NULL DEFAULT 0,

    CONSTRAINT FK_NO_SHOW_RESERVATION
        FOREIGN KEY (ReservationID)
        REFERENCES RESERVATION(ReservationID),

    CONSTRAINT UQ_NO_SHOW_RESERVATION
        UNIQUE (ReservationID)
);
GO


-- 13. SERVICE
CREATE TABLE SERVICE (
    ServiceID INT IDENTITY(1,1) PRIMARY KEY,
    ServiceName VARCHAR(100) NOT NULL,
    ServiceType VARCHAR(50) NOT NULL
);
GO


-- 14. HOTEL_SERVICE
CREATE TABLE HOTEL_SERVICE (
    HotelServiceID INT IDENTITY(1,1) PRIMARY KEY,
    HotelID INT NOT NULL,
    ServiceID INT NOT NULL,
    ChargingBasis VARCHAR(30) NOT NULL,
    UnitPrice DECIMAL(10,2) NOT NULL,
    IsActive BIT NOT NULL DEFAULT 1,

    CONSTRAINT FK_HOTEL_SERVICE_HOTEL
        FOREIGN KEY (HotelID) REFERENCES HOTEL(HotelID),

    CONSTRAINT FK_HOTEL_SERVICE_SERVICE
        FOREIGN KEY (ServiceID) REFERENCES SERVICE(ServiceID),

    CONSTRAINT UQ_HOTEL_SERVICE
        UNIQUE (HotelID, ServiceID)
);
GO


-- 15. RESERVATION_SERVICE
CREATE TABLE RESERVATION_SERVICE (
    ReservationServiceID INT IDENTITY(1,1) PRIMARY KEY,
    ReservationID INT NOT NULL,
    HotelServiceID INT NOT NULL,
    ReservationRoomID INT NULL,
    PurchasedDateTime DATETIME2 NOT NULL DEFAULT SYSDATETIME(),   -- ADDED (M3-Q4, Q6)
    Quantity INT NOT NULL,
    UnitPrice DECIMAL(10,2) NOT NULL,                              -- price at purchase (Section 9)
    ServiceCharge AS (Quantity * UnitPrice) PERSISTED,             -- CHANGED: computed, not typed in

    CONSTRAINT FK_RESERVATION_SERVICE_RESERVATION
        FOREIGN KEY (ReservationID)
        REFERENCES RESERVATION(ReservationID),

    CONSTRAINT FK_RESERVATION_SERVICE_HOTEL_SERVICE
        FOREIGN KEY (HotelServiceID)
        REFERENCES HOTEL_SERVICE(HotelServiceID),

    CONSTRAINT FK_RESERVATION_SERVICE_RESERVATION_ROOM
        FOREIGN KEY (ReservationRoomID)
        REFERENCES RESERVATION_ROOM(ReservationRoomID)
);
GO


-- 16. EXTRA_ITEM
CREATE TABLE EXTRA_ITEM (
    ExtraItemID INT IDENTITY(1,1) PRIMARY KEY,
    ItemName VARCHAR(100) NOT NULL,
    ItemType VARCHAR(50) NOT NULL
);
GO


-- 17. HOTEL_EXTRA_ITEM
CREATE TABLE HOTEL_EXTRA_ITEM (
    HotelExtraItemID INT IDENTITY(1,1) PRIMARY KEY,
    HotelID INT NOT NULL,
    ExtraItemID INT NOT NULL,
    AvailableQuantity INT NOT NULL,
    UnitCharge DECIMAL(10,2) NOT NULL,

    CONSTRAINT FK_HOTEL_EXTRA_ITEM_HOTEL
        FOREIGN KEY (HotelID) REFERENCES HOTEL(HotelID),

    CONSTRAINT FK_HOTEL_EXTRA_ITEM_EXTRA_ITEM
        FOREIGN KEY (ExtraItemID)
        REFERENCES EXTRA_ITEM(ExtraItemID),

    CONSTRAINT UQ_HOTEL_EXTRA_ITEM
        UNIQUE (HotelID, ExtraItemID)
);
GO


-- 18. RESERVATION_ROOM_EXTRA
CREATE TABLE RESERVATION_ROOM_EXTRA (
    ReservationRoomExtraID INT IDENTITY(1,1) PRIMARY KEY,
    ReservationRoomID INT NOT NULL,
    HotelExtraItemID INT NOT NULL,
    Quantity INT NOT NULL,
    UnitPrice DECIMAL(10,2) NOT NULL,

    CONSTRAINT FK_RESERVATION_ROOM_EXTRA_RESERVATION_ROOM
        FOREIGN KEY (ReservationRoomID)
        REFERENCES RESERVATION_ROOM(ReservationRoomID),

    CONSTRAINT FK_RESERVATION_ROOM_EXTRA_HOTEL_EXTRA_ITEM
        FOREIGN KEY (HotelExtraItemID)
        REFERENCES HOTEL_EXTRA_ITEM(HotelExtraItemID)
);
GO


-- 19. ROOM_MAINTENANCE
CREATE TABLE ROOM_MAINTENANCE (
    MaintenanceID INT IDENTITY(1,1) PRIMARY KEY,
    RoomID INT NOT NULL,
    MaintenanceStartDate DATETIME2 NOT NULL,
    ExpectedCompletionDate DATETIME2 NOT NULL,
    ActualCompletionDate DATETIME2 NULL,
    MaintenanceReason VARCHAR(255) NOT NULL,
    MaintenanceStatus VARCHAR(30) NOT NULL,

    CONSTRAINT FK_ROOM_MAINTENANCE_ROOM
        FOREIGN KEY (RoomID) REFERENCES ROOM(RoomID)
);
GO


-- 20. BILL
CREATE TABLE BILL (
    BillID INT IDENTITY(1,1) PRIMARY KEY,
    ReservationID INT NOT NULL,
    BillDate DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    BillStatus VARCHAR(20) NOT NULL,

    CONSTRAINT FK_BILL_RESERVATION
        FOREIGN KEY (ReservationID)
        REFERENCES RESERVATION(ReservationID),

    CONSTRAINT UQ_BILL_RESERVATION
        UNIQUE (ReservationID)
);
GO


-- 21. BILL_LINE
CREATE TABLE BILL_LINE (
    BillLineID INT IDENTITY(1,1) PRIMARY KEY,
    BillID INT NOT NULL,
    LineType VARCHAR(30) NOT NULL,
    Description VARCHAR(255) NOT NULL,
    Quantity INT NOT NULL,
    UnitPrice DECIMAL(10,2) NOT NULL,
    LineAmount DECIMAL(10,2) NOT NULL,

    CONSTRAINT FK_BILL_LINE_BILL
        FOREIGN KEY (BillID) REFERENCES BILL(BillID)
);
GO


-- 22. PAYMENT
CREATE TABLE PAYMENT (
    PaymentID INT IDENTITY(1,1) PRIMARY KEY,
    BillID INT NOT NULL,
    PaymentDate DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    PaymentAmount DECIMAL(10,2) NOT NULL,
    PaymentMethod VARCHAR(30) NOT NULL,
    PaymentType VARCHAR(20) NOT NULL,
    ReferenceNo VARCHAR(100),

    CONSTRAINT FK_PAYMENT_BILL
        FOREIGN KEY (BillID) REFERENCES BILL(BillID)
);
GO


/* ---------------------------------------------------------------------
   DEVELOPMENT RESET (optional): uncomment to drop every table so this
   script can be re-run on an existing database. Deletes all data.

IF OBJECT_ID('PAYMENT') IS NOT NULL DROP TABLE PAYMENT;
IF OBJECT_ID('BILL_LINE') IS NOT NULL DROP TABLE BILL_LINE;
IF OBJECT_ID('BILL') IS NOT NULL DROP TABLE BILL;
IF OBJECT_ID('ROOM_MAINTENANCE') IS NOT NULL DROP TABLE ROOM_MAINTENANCE;
IF OBJECT_ID('RESERVATION_ROOM_EXTRA') IS NOT NULL DROP TABLE RESERVATION_ROOM_EXTRA;
IF OBJECT_ID('HOTEL_EXTRA_ITEM') IS NOT NULL DROP TABLE HOTEL_EXTRA_ITEM;
IF OBJECT_ID('EXTRA_ITEM') IS NOT NULL DROP TABLE EXTRA_ITEM;
IF OBJECT_ID('RESERVATION_SERVICE') IS NOT NULL DROP TABLE RESERVATION_SERVICE;
IF OBJECT_ID('HOTEL_SERVICE') IS NOT NULL DROP TABLE HOTEL_SERVICE;
IF OBJECT_ID('SERVICE') IS NOT NULL DROP TABLE SERVICE;
IF OBJECT_ID('NO_SHOW') IS NOT NULL DROP TABLE NO_SHOW;
IF OBJECT_ID('CANCELLATION') IS NOT NULL DROP TABLE CANCELLATION;
IF OBJECT_ID('RESERVATION_CHANGE') IS NOT NULL DROP TABLE RESERVATION_CHANGE;
IF OBJECT_ID('ROOM_OCCUPANT') IS NOT NULL DROP TABLE ROOM_OCCUPANT;
IF OBJECT_ID('RESERVATION_ROOM') IS NOT NULL DROP TABLE RESERVATION_ROOM;
IF OBJECT_ID('RESERVATION') IS NOT NULL DROP TABLE RESERVATION;
IF OBJECT_ID('RATE_PLAN') IS NOT NULL DROP TABLE RATE_PLAN;
IF OBJECT_ID('GUEST') IS NOT NULL DROP TABLE GUEST;
IF OBJECT_ID('ROOM_RATE') IS NOT NULL DROP TABLE ROOM_RATE;
IF OBJECT_ID('ROOM') IS NOT NULL DROP TABLE ROOM;
IF OBJECT_ID('ROOM_CATEGORY') IS NOT NULL DROP TABLE ROOM_CATEGORY;
IF OBJECT_ID('HOTEL') IS NOT NULL DROP TABLE HOTEL;
GO
--------------------------------------------------------------------- */
GO

/* ==================== constraints/member1_constraint.sql ==================== */
/*
 Member      : Member 1
 Item        : Constraint
 Purpose     : Stop impossible stay dates, impossible check-in / check-out times and unknown reservation statuses
 Business rule supported : A stay has at least one night; a guest cannot check out without checking in first;
                           "A reservation may be Pending, Confirmed, Checked In, Checked Out, or Cancelled"
 Approach    : CHECK constraints on RESERVATION_ROOM and RESERVATION. Each one is dropped first if it exists,
               so the script can be re-run and the latest version always applies.
 Justification : The overlap test used by the availability query, trigger and procedure
                 (existing.CheckInDate < new.CheckOutDate AND existing.CheckOutDate > new.CheckInDate)
                 only works when every stay has at least one night. Several queries look for an exact status
                 (M1-Q2, M1-Q5, M1-Q6), so a misspelt one would be missing from them without any error.
                 Each rule needs only the row being saved, so a CHECK is enough. The engine applies it to every
                 insert and update, so no application code can bypass it. A trigger would need more code for the same result.
 Depends on  : RESERVATION_ROOM, RESERVATION
*/

USE GSHG;
GO

-- 1. A stay must have at least one night
ALTER TABLE dbo.RESERVATION_ROOM DROP CONSTRAINT IF EXISTS CK_RESERVATION_ROOM_StayDates;
GO
ALTER TABLE dbo.RESERVATION_ROOM
ADD CONSTRAINT CK_RESERVATION_ROOM_StayDates
CHECK (CheckOutDate > CheckInDate);
GO

-- 2. An actual check-out needs an actual check-in, and must be later than it (both are NULL until they happen)
ALTER TABLE dbo.RESERVATION_ROOM DROP CONSTRAINT IF EXISTS CK_RESERVATION_ROOM_ActualTimes;
GO
ALTER TABLE dbo.RESERVATION_ROOM
ADD CONSTRAINT CK_RESERVATION_ROOM_ActualTimes
CHECK (ActualCheckOut IS NULL
       OR (ActualCheckIn IS NOT NULL AND ActualCheckOut > ActualCheckIn));
GO

-- 3. Only the five statuses in the case study are allowed
ALTER TABLE dbo.RESERVATION DROP CONSTRAINT IF EXISTS CK_RESERVATION_Status;
GO
ALTER TABLE dbo.RESERVATION
ADD CONSTRAINT CK_RESERVATION_Status
CHECK (ReservationStatus IN ('Pending', 'Confirmed', 'Checked In',
                             'Checked Out', 'Cancelled'));
GO

/* ==================== constraints/member2_constraint.sql ==================== */
/*
 Member      : Member 2
 Item        : Constraint
 Purpose     : Enforce business-rule constraints on guests, room occupants, and room categories
 Business rule supported : R4 (Maximum occupancy), R8 (Person staying must be recorded), R9/R10 (Age rules; age band is derived from DateOfBirth, so no GuestType column)
 Approach    : Add CHECK constraints to GUEST, ROOM_OCCUPANT, and ROOM_CATEGORY with re-runnable IF NOT EXISTS checks
 Justification : Prevents invalid data (future birth dates, zero/negative max occupancy) at the database engine level
 Depends on  : GUEST, ROOM_OCCUPANT, ROOM_CATEGORY
*/

USE GSHG;
GO

-- 1. Date of Birth cannot be in the future (GUEST)
IF NOT EXISTS (
    SELECT 1 FROM sys.check_constraints WHERE name = 'CK_GUEST_DateOfBirth'
)
BEGIN
    ALTER TABLE GUEST
    ADD CONSTRAINT CK_GUEST_DateOfBirth
    CHECK (DateOfBirth <= CAST(SYSDATETIME() AS DATE));
END
GO

-- 2. Room category MaxOccupancy must be a positive integer greater than zero (ROOM_CATEGORY)
IF NOT EXISTS (
    SELECT 1 FROM sys.check_constraints WHERE name = 'CK_ROOM_CATEGORY_MaxOccupancy'
)
BEGIN
    ALTER TABLE ROOM_CATEGORY
    ADD CONSTRAINT CK_ROOM_CATEGORY_MaxOccupancy
    CHECK (MaxOccupancy > 0);
END
GO

/* ==================== constraints/member3_constraint.sql ==================== */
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

/* ==================== constraints/member4_constraint.sql ==================== */

USE GSHG;
GO

/* ==========================================
   MEMBER 4 - CONSTRAINT
   Ensure cancellation charge is not negative
   ========================================== */

IF NOT EXISTS
(
    SELECT 1
    FROM sys.check_constraints
    WHERE name = 'CK_CANCELLATION_CHARGE'
      AND parent_object_id = OBJECT_ID('dbo.CANCELLATION')
)
BEGIN
    ALTER TABLE dbo.CANCELLATION
    ADD CONSTRAINT CK_CANCELLATION_CHARGE
    CHECK (CancellationCharge >= 0);
END;
GO

/* ==================== constraints/member5_constraint.sql ==================== */
/*
 Member      : Member 5
 Item        : Constraint
 Purpose     : Keep billing, payment and maintenance data valid
 Business rule supported : "Payments and refunds must be recorded so that the outstanding balance can be determined";
                           "Rooms taken out of service for maintenance cannot be assigned during the maintenance period"
 Approach    : CHECK constraints (re-runnable):
               1. PAYMENT.PaymentAmount > 0 and PaymentType is Payment or Refund. A refund is stored as a positive
                  amount with type 'Refund', so the sign never has to be guessed.
               2. BILL_LINE.LineAmount = Quantity * UnitPrice, and LineType is one of the known values.
                  A discount is a line with a negative unit price.
               3. ROOM_MAINTENANCE dates are in order.
 Justification : The balance query (M5-Q1, Q2) is SUM(lines) - (payments - refunds). If amounts could be zero,
                 negative or inconsistent with quantity x price, every balance and revenue figure would be wrong.
 Depends on  : PAYMENT, BILL_LINE, ROOM_MAINTENANCE
*/

USE GSHG;
GO

-- 1a. A payment or refund amount must be positive
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_PAYMENT_Amount' AND parent_object_id = OBJECT_ID('dbo.PAYMENT'))
BEGIN
    ALTER TABLE dbo.PAYMENT ADD CONSTRAINT CK_PAYMENT_Amount CHECK (PaymentAmount > 0);
END
GO

-- 1b. PaymentType is Payment or Refund
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_PAYMENT_Type' AND parent_object_id = OBJECT_ID('dbo.PAYMENT'))
BEGIN
    ALTER TABLE dbo.PAYMENT ADD CONSTRAINT CK_PAYMENT_Type CHECK (PaymentType IN ('Payment', 'Refund'));
END
GO

-- 2a. A bill line amount must equal quantity x unit price
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_BILL_LINE_Amount' AND parent_object_id = OBJECT_ID('dbo.BILL_LINE'))
BEGIN
    ALTER TABLE dbo.BILL_LINE ADD CONSTRAINT CK_BILL_LINE_Amount CHECK (LineAmount = Quantity * UnitPrice);
END
GO

-- 2b. Known bill line types
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_BILL_LINE_Type' AND parent_object_id = OBJECT_ID('dbo.BILL_LINE'))
BEGIN
    ALTER TABLE dbo.BILL_LINE
    ADD CONSTRAINT CK_BILL_LINE_Type
    CHECK (LineType IN ('Room', 'Service', 'Extra Item', 'Discount', 'Additional Charge'));
END
GO

-- 3. Maintenance cannot end before it starts
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_ROOM_MAINTENANCE_Dates' AND parent_object_id = OBJECT_ID('dbo.ROOM_MAINTENANCE'))
BEGIN
    ALTER TABLE dbo.ROOM_MAINTENANCE
    ADD CONSTRAINT CK_ROOM_MAINTENANCE_Dates
    CHECK (ExpectedCompletionDate >= MaintenanceStartDate
           AND (ActualCompletionDate IS NULL OR ActualCompletionDate >= MaintenanceStartDate));
END
GO

/* ==================== procedures/member1_procedure.sql ==================== */
/*
 Member      : Member 1
 Item        : Stored Procedure
 Purpose     : Assign the first available physical room to a booked room line
 Business rule supported : "A room cannot be assigned to overlapping active stays"; maintenance blocks assignment;
                           "Accessible rooms can be requested but may only be assigned to guests when the room is available"
 Approach    : sp_AssignAvailableRoom(@ReservationRoomID) works in one transaction:
               1. read and lock the booked room line, and check that it can still be given a room,
               2. lock the row of the hotel, so that calls for the same hotel run one after another,
               3. find the lowest room number with no overlapping stay and no overlapping maintenance.
                  A guest who asked for an accessible room only gets an accessible room. Other guests get one
                  only when no ordinary room is free,
               4. save the room in RESERVATION_ROOM.RoomID and return the result.
               If any step fails, the whole transaction is rolled back and the error is passed to the caller.
 Justification : The hotel is locked BEFORE the search. A second clerk of the same hotel waits at step 2, then searches
                 and sees the first clerk's booking, so both cannot get the same room. Other hotels are not held up.
                 Keeping the search in the database means every application allocates rooms the same way.
                 trg_ValidateRoomAssignment remains as the safety net.
 Depends on  : RESERVATION_ROOM, RESERVATION, ROOM, ROOM_CATEGORY, HOTEL, ROOM_MAINTENANCE
*/

USE GSHG;
GO

CREATE OR ALTER PROCEDURE sp_AssignAvailableRoom
    @ReservationRoomID INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @ReservationID INT, @HotelID INT, @CategoryID INT,
                @CheckIn DATE, @CheckOut DATE, @NeedAccessible BIT,
                @CurrentRoomID INT, @Status VARCHAR(20);

        -- 1. Read the booking line and lock it, so two sessions cannot work
        --    on the same line
        SELECT @ReservationID = rr.ReservationID, @HotelID = r.HotelID,
               @CategoryID = rr.RoomCategoryID,
               @CheckIn = rr.CheckInDate, @CheckOut = rr.CheckOutDate,
               @NeedAccessible = rr.RequiresAccessibleRoom,
               @CurrentRoomID = rr.RoomID, @Status = r.ReservationStatus
        FROM RESERVATION_ROOM rr WITH (UPDLOCK)
        JOIN RESERVATION r ON r.ReservationID = rr.ReservationID
        WHERE rr.ReservationRoomID = @ReservationRoomID;

        IF @ReservationID IS NULL
            THROW 51001, 'Invalid ReservationRoomID: record does not exist.', 1;
        IF @Status NOT IN ('Pending', 'Confirmed')
            THROW 51002,
                'Only Pending or Confirmed reservations can be given a room.',
                1;
        IF @CurrentRoomID IS NOT NULL
            THROW 51003,
                'This booked room already has a physical room assigned.',
                1;

        -- 2. Lock the row of the hotel. Another call for the same hotel waits
        --    here until this transaction ends, then searches the up-to-date
        --    data. Calls for other hotels do not have to wait.
        DECLARE @LockedHotelID INT;
        SELECT @LockedHotelID = HotelID
        FROM HOTEL WITH (UPDLOCK)
        WHERE HotelID = @HotelID;

        -- 3. Lowest room number that is free for the whole stay
        DECLARE @RoomID INT;

        SELECT TOP (1) @RoomID = rm.RoomID
        FROM ROOM rm
        WHERE rm.HotelID = @HotelID
          AND rm.RoomCategoryID = @CategoryID
          AND (@NeedAccessible = 0 OR rm.IsAccessible = 1)
          -- no overlapping stay (a cancelled one does not hold the room)
          AND NOT EXISTS (
                SELECT 1
                FROM RESERVATION_ROOM o
                JOIN RESERVATION ro ON ro.ReservationID = o.ReservationID
                WHERE o.RoomID = rm.RoomID
                  AND ro.ReservationStatus <> 'Cancelled'
                  AND o.CheckInDate < @CheckOut
                  AND ISNULL(CAST(o.ActualCheckOut AS DATE),
                             o.CheckOutDate) > @CheckIn)
          -- no overlapping maintenance (an overdue job still blocks the room)
          AND NOT EXISTS (
                SELECT 1
                FROM ROOM_MAINTENANCE m
                WHERE m.RoomID = rm.RoomID
                  AND m.MaintenanceStartDate < CAST(@CheckOut AS DATETIME2)
                  AND (m.ActualCompletionDate > CAST(@CheckIn AS DATETIME2)
                       OR (m.ActualCompletionDate IS NULL
                           AND (m.ExpectedCompletionDate
                                    > CAST(@CheckIn AS DATETIME2)
                                OR m.ExpectedCompletionDate < SYSDATETIME()))))
        ORDER BY rm.IsAccessible ASC,   -- keep accessible rooms for last
                 rm.RoomNumber ASC;

        IF @RoomID IS NULL
            THROW 51004,
                'No available room of the booked category for these dates.',
                1;

        -- 4. Save the room (this fires trg_ValidateRoomAssignment)
        UPDATE RESERVATION_ROOM
        SET RoomID = @RoomID
        WHERE ReservationRoomID = @ReservationRoomID;

        COMMIT TRANSACTION;

        SELECT rr.ReservationRoomID, rr.ReservationID, h.HotelName,
               rm.RoomNumber, rc.CategoryName, rr.CheckInDate,
               rr.CheckOutDate, rm.IsAccessible,
               'Room assigned successfully.' AS StatusMessage
        FROM RESERVATION_ROOM rr
        JOIN ROOM rm ON rm.RoomID = rr.RoomID
        JOIN HOTEL h ON h.HotelID = rm.HotelID
        JOIN ROOM_CATEGORY rc ON rc.RoomCategoryID = rm.RoomCategoryID
        WHERE rr.ReservationRoomID = @ReservationRoomID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ==================== procedures/member2_procedure.sql ==================== */
/*
 Member      : Member 2
 Item        : Stored Procedure
 Purpose     : Securely assign a guest to an allocated room with occupancy capacity validation and age classification
 Business rule supported : R4 (Maximum occupancy), R8 (Every person staying must be recorded), R9 (Adult stay rule), R10 (Age classification)
 Approach    : Encapsulates validation and insertion within a transaction, checking existing room occupants against category capacity and validating guest age
 Justification : Centralises room assignment logic in the database, preventing race conditions and ensuring business rules are consistently enforced
 Depends on  : GUEST, RESERVATION_ROOM, ROOM_CATEGORY, ROOM_OCCUPANT
*/

USE GSHG;
GO

-- 1. Procedure: sp_AssignGuestToRoom
-- Validates capacity and assigns a guest to a booked room and reports the age-based classification (derived, not stored)
CREATE OR ALTER PROCEDURE sp_AssignGuestToRoom
    @ReservationRoomID INT,
    @GuestID INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- 1. Verify ReservationRoom exists
        IF NOT EXISTS (SELECT 1 FROM RESERVATION_ROOM WHERE ReservationRoomID = @ReservationRoomID)
        BEGIN
            THROW 50001, 'Invalid ReservationRoomID: Record does not exist.', 1;
        END

        -- 2. Verify Guest exists
        IF NOT EXISTS (SELECT 1 FROM GUEST WHERE GuestID = @GuestID)
        BEGIN
            THROW 50002, 'Invalid GuestID: Guest does not exist.', 1;
        END

        -- 3. Check if guest is already assigned to this reservation room
        IF EXISTS (SELECT 1 FROM ROOM_OCCUPANT WHERE ReservationRoomID = @ReservationRoomID AND GuestID = @GuestID)
        BEGIN
            THROW 50003, 'Guest is already assigned as an occupant for this room.', 1;
        END

        -- 4. Check Maximum Occupancy for this room's category
        DECLARE @CurrentOccupants INT;
        DECLARE @MaxOccupancy INT;
        DECLARE @CheckInDate DATE;

        SELECT 
            @CurrentOccupants = COUNT(ro.RoomOccupantID),
            @MaxOccupancy = rc.MaxOccupancy,
            @CheckInDate = rr.CheckInDate
        FROM RESERVATION_ROOM rr
        JOIN ROOM_CATEGORY rc ON rr.RoomCategoryID = rc.RoomCategoryID
        LEFT JOIN ROOM_OCCUPANT ro ON rr.ReservationRoomID = ro.ReservationRoomID
        WHERE rr.ReservationRoomID = @ReservationRoomID
        GROUP BY rc.MaxOccupancy, rr.CheckInDate;

        IF @CurrentOccupants >= @MaxOccupancy
        BEGIN
            THROW 50004, 'Cannot assign guest: Room has reached its maximum occupancy limit.', 1;
        END

        -- 5. Derive the age band at the scheduled check-in date (not stored: GuestType column was removed)
        DECLARE @DateOfBirth DATE;
        DECLARE @GuestType VARCHAR(20);
        SELECT @DateOfBirth = DateOfBirth FROM GUEST WHERE GuestID = @GuestID;

        IF @DateOfBirth IS NULL
            SET @GuestType = 'Unknown';
        ELSE
        BEGIN
            DECLARE @CalculatedAge INT;
            SET @CalculatedAge = DATEDIFF(YEAR, @DateOfBirth, @CheckInDate) -
                CASE
                    WHEN DATEADD(YEAR, DATEDIFF(YEAR, @DateOfBirth, @CheckInDate), @DateOfBirth) > @CheckInDate
                    THEN 1 ELSE 0
                END;
            SET @GuestType = CASE WHEN @CalculatedAge >= 18 THEN 'Adult'
                                  WHEN @CalculatedAge >= 2  THEN 'Child'
                                  ELSE 'Infant' END;
        END

        -- 6. Insert occupant record
        INSERT INTO ROOM_OCCUPANT (ReservationRoomID, GuestID)
        VALUES (@ReservationRoomID, @GuestID);

        DECLARE @NewRoomOccupantID INT = SCOPE_IDENTITY();

        COMMIT TRANSACTION;

        SELECT 
            @NewRoomOccupantID AS NewRoomOccupantID,
            @ReservationRoomID AS ReservationRoomID,
            @GuestID AS GuestID,
            @GuestType AS DerivedAgeBand,
            'Guest successfully assigned to room.' AS StatusMessage;

    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        THROW;
    END CATCH
END;
GO

-- 2. Procedure: sp_GetHotelOccupancySummary
-- Calculates monthly occupied room-nights, capacity, and occupancy percentage for a hotel
CREATE OR ALTER PROCEDURE sp_GetHotelOccupancySummary
    @HotelID INT,
    @Month INT,
    @Year INT
AS
BEGIN
    SET NOCOUNT ON;

    -- Validate input parameters
    IF NOT EXISTS (SELECT 1 FROM HOTEL WHERE HotelID = @HotelID)
    BEGIN
        THROW 50010, 'Invalid HotelID: Hotel does not exist.', 1;
    END

    IF @Month < 1 OR @Month > 12 OR @Year < 2000
    BEGIN
        THROW 50011, 'Invalid Month or Year parameter.', 1;
    END

    DECLARE @MonthStart DATE = DATEFROMPARTS(@Year, @Month, 1);
    DECLARE @MonthEnd DATE = EOMONTH(@MonthStart);
    DECLARE @DaysInMonth INT = DAY(@MonthEnd);
    DECLARE @MonthEndPlusOne DATE = DATEADD(DAY, 1, @MonthEnd);

    -- Calculate total available room nights for the hotel
    DECLARE @TotalRooms INT;
    SELECT @TotalRooms = COUNT(*) FROM ROOM WHERE HotelID = @HotelID;
    DECLARE @TotalAvailableRoomNights INT = @TotalRooms * @DaysInMonth;

    -- Calculate occupied room nights within the month for non-cancelled reservations
    ;WITH StayNights AS (
        SELECT 
            rr.ReservationRoomID,
            rr.RoomID,
            CASE WHEN rr.CheckInDate > @MonthStart THEN rr.CheckInDate ELSE @MonthStart END AS OverlapStart,
            CASE WHEN rr.CheckOutDate < @MonthEndPlusOne THEN rr.CheckOutDate ELSE @MonthEndPlusOne END AS OverlapEnd
        FROM RESERVATION_ROOM rr
        JOIN RESERVATION r ON rr.ReservationID = r.ReservationID
        JOIN ROOM rm ON rr.RoomID = rm.RoomID
        WHERE rm.HotelID = @HotelID
          AND r.ReservationStatus IN ('Confirmed', 'Checked In', 'Checked Out')
          AND rr.CheckInDate < @MonthEndPlusOne
          AND rr.CheckOutDate > @MonthStart
    ),
    OccupiedNights AS (
        SELECT 
            SUM(DATEDIFF(DAY, OverlapStart, OverlapEnd)) AS TotalOccupiedRoomNights,
            COUNT(DISTINCT RoomID) AS DistinctRoomsBooked
        FROM StayNights
    ),
    GuestCounts AS (
        SELECT 
            COUNT(DISTINCT ro.GuestID) AS DistinctGuestsStaying
        FROM StayNights sn
        JOIN ROOM_OCCUPANT ro ON sn.ReservationRoomID = ro.ReservationRoomID
    )
    SELECT 
        h.HotelID,
        h.HotelName,
        @Month AS TargetMonth,
        @Year AS TargetYear,
        @TotalRooms AS TotalRoomsAtHotel,
        @TotalAvailableRoomNights AS TotalAvailableRoomNights,
        ISNULL(o.TotalOccupiedRoomNights, 0) AS OccupiedRoomNights,
        ISNULL(o.DistinctRoomsBooked, 0) AS DistinctRoomsBooked,
        ISNULL(g.DistinctGuestsStaying, 0) AS DistinctGuestsCount,
        CASE 
            WHEN @TotalAvailableRoomNights > 0 
            THEN CAST((ISNULL(o.TotalOccupiedRoomNights, 0) * 100.0 / @TotalAvailableRoomNights) AS DECIMAL(5,2))
            ELSE 0.00 
        END AS OccupancyRatePercentage
    FROM HOTEL h
    CROSS JOIN OccupiedNights o
    CROSS JOIN GuestCounts g
    WHERE h.HotelID = @HotelID;
END;
GO

/* ==================== procedures/member3_procedure.sql ==================== */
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

/* ==================== procedures/member4_procedure.sql ==================== */

USE GSHG;
GO

/* ==========================================
   MEMBER 4 - STORED PROCEDURE
   Record a reservation cancellation
   ========================================== */

CREATE OR ALTER PROCEDURE usp_RecordReservationCancellation
    @ReservationID INT,
    @CancellationReason VARCHAR(255),
    @CancellationDate DATETIME2 = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- Use the current date and time if no date is supplied.
        IF @CancellationDate IS NULL
            SET @CancellationDate = SYSDATETIME();

        -- Check whether the reservation exists.
        IF NOT EXISTS (
            SELECT 1
            FROM RESERVATION
            WHERE ReservationID = @ReservationID
        )
        BEGIN
            THROW 50001, 'Reservation does not exist.', 1;
        END;

        -- Check whether the reservation has already been cancelled.
        IF EXISTS (
            SELECT 1
            FROM CANCELLATION
            WHERE ReservationID = @ReservationID
        )
        BEGIN
            THROW 50002, 'This reservation has already been cancelled.', 1;
        END;

        -- Only Pending or Confirmed reservations can be cancelled.
        IF NOT EXISTS (
            SELECT 1
            FROM RESERVATION
            WHERE ReservationID = @ReservationID
              AND ReservationStatus IN ('Pending', 'Confirmed')
        )
        BEGIN
            THROW 50003, 'Only Pending or Confirmed reservations can be cancelled.', 1;
        END;

        -- Insert the cancellation record.
        -- The trigger calculates the applicable charge.
        INSERT INTO CANCELLATION
        (
            ReservationID,
            CancellationDate,
            CancellationReason,
            CancellationCharge
        )
        VALUES
        (
            @ReservationID,
            @CancellationDate,
            @CancellationReason,
            0
        );

        COMMIT TRANSACTION;

        -- Display the cancellation result.
        SELECT
            C.CancellationID,
            C.ReservationID,
            C.CancellationDate,
            C.CancellationReason,
            C.CancellationCharge,
            R.ReservationStatus
        FROM CANCELLATION AS C
        INNER JOIN RESERVATION AS R
            ON C.ReservationID = R.ReservationID
        WHERE C.ReservationID = @ReservationID;

    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        THROW;
    END CATCH;
END;
GO

/* ==================== procedures/member5_procedure.sql ==================== */
/*
 Member      : Member 5
 Item        : Stored Procedure
 Purpose     : Create the final bill for a checked-out reservation
 Business rule supported : "At check-out, the final bill includes room charges, optional services, applicable
                           discounts, and any additional charges"
 Approach    : sp_GenerateFinalBill(@ReservationID, @DiscountAmount, @DiscountDescription)
               - requires the reservation to be 'Checked Out' and to have no bill yet;
               - creates BILL and BILL_LINE rows in one transaction:
                   Room       one line per booked room (stored RoomCharge snapshot),
                   Service    one line per optional-service purchase,
                   Extra Item one line per extra bed / baby cot,
                   Discount   one negative line if @DiscountAmount > 0 (rejected if it exceeds the charges);
               - returns the bill summary (total, paid, outstanding balance).
 Justification : Billing touches four tables. One transaction guarantees the bill is either complete or not
                 created at all, and bill lines always use the prices stored at the time of the stay.
 Depends on  : RESERVATION, RESERVATION_ROOM, ROOM, ROOM_CATEGORY, RESERVATION_SERVICE, HOTEL_SERVICE, SERVICE,
               RESERVATION_ROOM_EXTRA, HOTEL_EXTRA_ITEM, EXTRA_ITEM, BILL, BILL_LINE, PAYMENT
*/

USE GSHG;
GO

CREATE OR ALTER PROCEDURE sp_GenerateFinalBill
    @ReservationID INT,
    @DiscountAmount DECIMAL(10,2) = 0,
    @DiscountDescription VARCHAR(255) = 'Discount'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM RESERVATION WHERE ReservationID = @ReservationID)
            THROW 55001, 'Reservation does not exist.', 1;
        IF NOT EXISTS (SELECT 1 FROM RESERVATION WHERE ReservationID = @ReservationID AND ReservationStatus = 'Checked Out')
            THROW 55002, 'A final bill can only be created for a Checked Out reservation.', 1;
        IF EXISTS (SELECT 1 FROM BILL WHERE ReservationID = @ReservationID)
            THROW 55003, 'This reservation already has a bill.', 1;
        IF @DiscountAmount < 0
            THROW 55004, 'DiscountAmount cannot be negative.', 1;

        BEGIN TRANSACTION;

        INSERT INTO BILL (ReservationID, BillDate, BillStatus)
        VALUES (@ReservationID, SYSDATETIME(), 'Unpaid');
        DECLARE @BillID INT = SCOPE_IDENTITY();

        -- Room charges (one line per booked room)
        INSERT INTO BILL_LINE (BillID, LineType, Description, Quantity, UnitPrice, LineAmount)
        SELECT @BillID, 'Room',
               CONCAT(rc.CategoryName, ' room ', ISNULL(rm.RoomNumber, 'unassigned'), ' - ',
                      DATEDIFF(DAY, rr.CheckInDate, rr.CheckOutDate), ' nights'),
               1, rr.RoomCharge, rr.RoomCharge
        FROM RESERVATION_ROOM rr
        JOIN ROOM_CATEGORY rc ON rc.RoomCategoryID = rr.RoomCategoryID
        LEFT JOIN ROOM rm ON rm.RoomID = rr.RoomID
        WHERE rr.ReservationID = @ReservationID;

        -- Optional services
        INSERT INTO BILL_LINE (BillID, LineType, Description, Quantity, UnitPrice, LineAmount)
        SELECT @BillID, 'Service', s.ServiceName, rs.Quantity, rs.UnitPrice, rs.Quantity * rs.UnitPrice
        FROM RESERVATION_SERVICE rs
        JOIN HOTEL_SERVICE hs ON hs.HotelServiceID = rs.HotelServiceID
        JOIN SERVICE s ON s.ServiceID = hs.ServiceID
        WHERE rs.ReservationID = @ReservationID;

        -- Extra beds and baby cots
        INSERT INTO BILL_LINE (BillID, LineType, Description, Quantity, UnitPrice, LineAmount)
        SELECT @BillID, 'Extra Item', ei.ItemName, rre.Quantity, rre.UnitPrice, rre.Quantity * rre.UnitPrice
        FROM RESERVATION_ROOM_EXTRA rre
        JOIN RESERVATION_ROOM rr ON rr.ReservationRoomID = rre.ReservationRoomID
        JOIN HOTEL_EXTRA_ITEM hei ON hei.HotelExtraItemID = rre.HotelExtraItemID
        JOIN EXTRA_ITEM ei ON ei.ExtraItemID = hei.ExtraItemID
        WHERE rr.ReservationID = @ReservationID;

        -- Discount (negative line; must not make the bill negative)
        IF @DiscountAmount > ISNULL((SELECT SUM(LineAmount) FROM BILL_LINE WHERE BillID = @BillID), 0)
            THROW 55005, 'DiscountAmount cannot exceed the total charges on the bill.', 1;

        IF @DiscountAmount > 0
            INSERT INTO BILL_LINE (BillID, LineType, Description, Quantity, UnitPrice, LineAmount)
            VALUES (@BillID, 'Discount', @DiscountDescription, 1, -@DiscountAmount, -@DiscountAmount);

        COMMIT TRANSACTION;

        SELECT b.BillID, b.ReservationID, b.BillStatus,
               ISNULL(t.BillTotal, 0) AS BillTotal,
               ISNULL(p.NetPaid, 0) AS NetPaid,
               ISNULL(t.BillTotal, 0) - ISNULL(p.NetPaid, 0) AS OutstandingBalance
        FROM BILL b
        OUTER APPLY (SELECT SUM(LineAmount) AS BillTotal FROM BILL_LINE WHERE BillID = b.BillID) t
        OUTER APPLY (
            SELECT SUM(CASE WHEN PaymentType = 'Refund' THEN -PaymentAmount ELSE PaymentAmount END) AS NetPaid
            FROM PAYMENT WHERE BillID = b.BillID) p
        WHERE b.BillID = @BillID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* ==================== triggers/member1_trigger.sql ==================== */
/*
 Member      : Member 1
 Item        : Trigger
 Purpose     : Validate every room allocation, so a room is never double-booked
 Business rule supported : "A room cannot be assigned to overlapping active stays";
                           "Rooms taken out of service for maintenance cannot be assigned to reservations during the maintenance period";
                           accessible rooms can be requested; guests may change their dates or category, but not the hotel
 Approach    : Trigger 1, trg_ValidateRoomAssignment (RESERVATION_ROOM, AFTER INSERT, UPDATE).
               For every saved row that has a RoomID it checks
               (1) the room fits the booking: same hotel, booked category, and accessible if the guest asked for it,
               (2) no other non-cancelled stay overlaps in the same room,
               (3) no maintenance period overlaps the stay.
               It joins the whole "inserted" table, so a statement that saves many rows is fully checked.
               Trigger 2, trg_ValidateReservationChange (RESERVATION, AFTER UPDATE).
               It refuses to move a reservation to another hotel, because its rooms, its services (Member 3) and the
               HotelID copies in CANCELLATION and NO_SHOW (Member 4) belong to the first hotel.
               When a cancelled reservation is brought back, it saves the same RoomID again. That fires trigger 1,
               so the two triggers do not need two copies of the checks.
 When a room becomes free :
               A stay holds the room until the day the guest really left, or the planned check-out date if the guest
               has not left yet. Maintenance holds the room until it is completed. If it is not completed, the
               expected date is used, and once that date has passed the room stays blocked until the job is closed.
 Justification : These rules compare rows of several tables, so a CHECK constraint cannot express them.
                 A trigger also covers inserts and updates that do not go through sp_AssignAvailableRoom.
 Depends on  : RESERVATION_ROOM, RESERVATION, ROOM, ROOM_MAINTENANCE
*/

USE GSHG;
GO

CREATE OR ALTER TRIGGER trg_ValidateRoomAssignment
ON RESERVATION_ROOM
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Other updates need no check. An actual check-in or check-out has already
    -- happened, so recording it is never refused.
    IF NOT (UPDATE(RoomID) OR UPDATE(CheckInDate) OR UPDATE(CheckOutDate)
            OR UPDATE(RoomCategoryID) OR UPDATE(ReservationID)
            OR UPDATE(RequiresAccessibleRoom))
        RETURN;

    -- Rows to check: a physical room is assigned and the reservation is not
    -- cancelled (a cancelled reservation no longer holds the room).
    -- StayEnd = the day the guest really left, or the planned check-out date
    -- if the guest has not left yet.
    SELECT i.ReservationRoomID, i.RoomID, i.RoomCategoryID, r.HotelID,
           i.RequiresAccessibleRoom,
           i.CheckInDate AS StayStart,
           ISNULL(CAST(i.ActualCheckOut AS DATE), i.CheckOutDate) AS StayEnd
    INTO #Rows
    FROM inserted i
    JOIN RESERVATION r ON r.ReservationID = i.ReservationID
    WHERE i.RoomID IS NOT NULL
      AND r.ReservationStatus <> 'Cancelled';

    -- 1. The room must fit the booking: same hotel, booked category, and
    --    accessible if the guest asked for it
    IF EXISTS (
        SELECT 1
        FROM #Rows x
        JOIN ROOM rm ON rm.RoomID = x.RoomID
        WHERE rm.HotelID <> x.HotelID
           OR rm.RoomCategoryID <> x.RoomCategoryID
           OR (x.RequiresAccessibleRoom = 1 AND rm.IsAccessible = 0)
    )
    BEGIN
        RAISERROR ('Room assignment rejected: the room must be in the reservation''s hotel and booked category, and accessible if requested.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    -- 2. No overlapping stay in the same room
    --    (two stays overlap when each one starts before the other one ends)
    IF EXISTS (
        SELECT 1
        FROM #Rows x
        JOIN RESERVATION_ROOM o ON o.RoomID = x.RoomID
                               AND o.ReservationRoomID <> x.ReservationRoomID
        JOIN RESERVATION ro ON ro.ReservationID = o.ReservationID
        WHERE ro.ReservationStatus <> 'Cancelled'
          AND o.CheckInDate < x.StayEnd
          AND ISNULL(CAST(o.ActualCheckOut AS DATE),
                     o.CheckOutDate) > x.StayStart
    )
    BEGIN
        RAISERROR ('Room assignment rejected: the room already has an active stay that overlaps these dates.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    -- 3. No overlapping maintenance period
    IF EXISTS (
        SELECT 1
        FROM #Rows x
        JOIN ROOM_MAINTENANCE m ON m.RoomID = x.RoomID
        WHERE m.MaintenanceStartDate < CAST(x.StayEnd AS DATETIME2)
          -- finished after the stay starts ...
          AND (m.ActualCompletionDate > CAST(x.StayStart AS DATETIME2)
               -- ... or still open: until the expected date, longer if overdue
               OR (m.ActualCompletionDate IS NULL
                   AND (m.ExpectedCompletionDate
                            > CAST(x.StayStart AS DATETIME2)
                        OR m.ExpectedCompletionDate < SYSDATETIME())))
    )
    BEGIN
        RAISERROR ('Room assignment rejected: the room is under maintenance during these dates.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END
END;
GO

-- Earlier name of trigger 2
DROP TRIGGER IF EXISTS trg_RecheckRoomsOnReservationChange;
GO

CREATE OR ALTER TRIGGER trg_ValidateReservationChange
ON RESERVATION
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT (UPDATE(ReservationStatus) OR UPDATE(HotelID))
        RETURN;

    -- 1. A reservation stays at the hotel where it was booked
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN deleted d ON d.ReservationID = i.ReservationID
        WHERE i.HotelID <> d.HotelID
    )
    BEGIN
        RAISERROR ('Reservation change rejected: a reservation cannot be moved to another hotel.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    -- 2. A cancelled reservation is brought back. Saving the same RoomID again
    --    fires trg_ValidateRoomAssignment. If one of its checks fails, the
    --    change to RESERVATION is rolled back as well.
    UPDATE rr
    SET RoomID = rr.RoomID
    FROM RESERVATION_ROOM rr
    JOIN inserted i ON i.ReservationID = rr.ReservationID
    JOIN deleted  d ON d.ReservationID = i.ReservationID
    WHERE rr.RoomID IS NOT NULL
      AND d.ReservationStatus = 'Cancelled'
      AND i.ReservationStatus <> 'Cancelled';
END;
GO

/* ==================== triggers/member2_trigger.sql ==================== */
/*
 Member      : Member 2
 Item        : Trigger
 Purpose     : Enforce maximum room occupancy limit and adult occupant requirement
 Business rule supported : R4 (Each room has a maximum occupancy), R8 (Every person staying must be recorded), R9 (At least one adult 18+ per occupied room)
 Approach    : AFTER triggers on ROOM_OCCUPANT (capacity + standing adult invariant) and RESERVATION_ROOM (adult presence at check-in)
 Justification : Multi-table aggregate constraints cannot be enforced via standard CHECK constraints. Triggers prevent bypassing capacity and age policies via direct table inserts or bulk updates.
 Depends on  : ROOM_OCCUPANT, RESERVATION_ROOM, ROOM_CATEGORY, GUEST
*/

USE GSHG;
GO

-- 1. Trigger: trg_EnforceMaxRoomOccupancy
-- Validates that room occupants do not exceed the category's MaxOccupancy limit
CREATE OR ALTER TRIGGER trg_EnforceMaxRoomOccupancy
ON ROOM_OCCUPANT
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT ro.ReservationRoomID
        FROM ROOM_OCCUPANT ro
        JOIN RESERVATION_ROOM rr ON ro.ReservationRoomID = rr.ReservationRoomID
        JOIN ROOM_CATEGORY rc ON rr.RoomCategoryID = rc.RoomCategoryID
        WHERE ro.ReservationRoomID IN (SELECT DISTINCT ReservationRoomID FROM inserted)
        GROUP BY ro.ReservationRoomID, rc.MaxOccupancy
        HAVING COUNT(ro.GuestID) > rc.MaxOccupancy
    )
    BEGIN
        RAISERROR ('Transaction aborted: Assigned occupants exceed the maximum occupancy limit for the room category (Rule R4).', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END
END;
GO

-- 2. Trigger: trg_ValidateAdultOccupantOnCheckIn
-- Enforces Case Study Rule R9 at the moment a room is checked in: at least one adult (18+)
-- must be registered when ActualCheckIn is first set (NULL -> timestamp).
CREATE OR ALTER TRIGGER trg_ValidateAdultOccupantOnCheckIn
ON RESERVATION_ROOM
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Trigger fires when ActualCheckIn is updated from NULL to a timestamp
    IF UPDATE(ActualCheckIn)
    BEGIN
        IF EXISTS (
            SELECT i.ReservationRoomID
            FROM inserted i
            JOIN deleted d ON i.ReservationRoomID = d.ReservationRoomID
            WHERE i.ActualCheckIn IS NOT NULL
              AND d.ActualCheckIn IS NULL
              AND NOT EXISTS (
                  SELECT 1
                  FROM ROOM_OCCUPANT ro
                  JOIN GUEST g ON ro.GuestID = g.GuestID
                  WHERE ro.ReservationRoomID = i.ReservationRoomID
                    AND (g.DateOfBirth IS NOT NULL
                            AND (DATEDIFF(YEAR, g.DateOfBirth, i.CheckInDate) - 
                                 CASE 
                                     WHEN DATEADD(YEAR, DATEDIFF(YEAR, g.DateOfBirth, i.CheckInDate), g.DateOfBirth) > i.CheckInDate 
                                     THEN 1 ELSE 0 
                                 END) >= 18)
              )
        )
        BEGIN
            RAISERROR ('Check-in failed: Case Study Rule R9 requires at least one registered adult (18+) occupant per room.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END
    END
END;
GO

-- 3. Trigger: trg_EnforceAdultOccupantOnOccupantChange
-- Keeps Rule R9 true as a standing invariant for rooms that are already checked in.
-- The check-in trigger above only validates at the NULL -> timestamp transition; it cannot
-- see a later DELETE or UPDATE of ROOM_OCCUPANT that removes the room's only adult. This
-- trigger closes that gap: for any ROOM_OCCUPANT insert/update/delete, if the affected room
-- has an ActualCheckIn set and is not yet checked out, it must still have at least one adult.
CREATE OR ALTER TRIGGER trg_EnforceAdultOccupantOnOccupantChange
ON ROOM_OCCUPANT
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    -- Collect every ReservationRoomID touched by this statement (inserted or deleted sides)
    IF EXISTS (
        SELECT rr.ReservationRoomID
        FROM RESERVATION_ROOM rr
        WHERE rr.ReservationRoomID IN (
                SELECT ReservationRoomID FROM inserted
                UNION
                SELECT ReservationRoomID FROM deleted
              )
          AND rr.ActualCheckIn IS NOT NULL          -- room is checked in
          AND rr.ActualCheckOut IS NULL             -- and not yet checked out
          AND NOT EXISTS (
              SELECT 1
              FROM ROOM_OCCUPANT ro
              JOIN GUEST g ON ro.GuestID = g.GuestID
              WHERE ro.ReservationRoomID = rr.ReservationRoomID
                AND (g.DateOfBirth IS NOT NULL
                        AND (DATEDIFF(YEAR, g.DateOfBirth, rr.CheckInDate) -
                             CASE 
                                 WHEN DATEADD(YEAR, DATEDIFF(YEAR, g.DateOfBirth, rr.CheckInDate), g.DateOfBirth) > rr.CheckInDate 
                                 THEN 1 ELSE 0 
                             END) >= 18)
          )
    )
    BEGIN
        RAISERROR ('Occupant change rejected: Case Study Rule R9 requires at least one registered adult (18+) in a checked-in room.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END
END;
GO

/* ==================== triggers/member3_trigger.sql ==================== */
/*
 Member      : Member 3
 Item        : Trigger
 Purpose     : A reservation may only buy services offered by its own hotel
 Business rule supported : "Hotels offer optional services" - each hotel has its own service list and prices
 Approach    : AFTER INSERT, UPDATE trigger on RESERVATION_SERVICE. It rejects a purchase when
               (1) the HOTEL_SERVICE belongs to a different hotel than the reservation,
               (2) the hotel service is switched off (IsActive = 0) for a new purchase, or
               (3) the optional ReservationRoomID belongs to a different reservation.
 Justification : These rules join three tables (RESERVATION_SERVICE, HOTEL_SERVICE, RESERVATION),
                 which a CHECK constraint or a foreign key cannot do.
 Depends on  : RESERVATION_SERVICE, HOTEL_SERVICE, RESERVATION, RESERVATION_ROOM
*/

USE GSHG;
GO

CREATE OR ALTER TRIGGER trg_ValidateReservationService
ON RESERVATION_SERVICE
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- 1. Service must be offered by the reservation's hotel
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN RESERVATION r ON r.ReservationID = i.ReservationID
        JOIN HOTEL_SERVICE hs ON hs.HotelServiceID = i.HotelServiceID
        WHERE hs.HotelID <> r.HotelID
    )
    BEGIN
        RAISERROR ('Service purchase rejected: the service is offered by a different hotel than the reservation''s hotel.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    -- 2. A switched-off service cannot be newly purchased (existing rows are not re-checked on update)
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN HOTEL_SERVICE hs ON hs.HotelServiceID = i.HotelServiceID
        WHERE hs.IsActive = 0
          AND NOT EXISTS (SELECT 1 FROM deleted d WHERE d.ReservationServiceID = i.ReservationServiceID)
    )
    BEGIN
        RAISERROR ('Service purchase rejected: this hotel service is not active.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    -- 3. If the purchase is linked to a booked room, that room must belong to the same reservation
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN RESERVATION_ROOM rr ON rr.ReservationRoomID = i.ReservationRoomID
        WHERE i.ReservationRoomID IS NOT NULL
          AND rr.ReservationID <> i.ReservationID
    )
    BEGIN
        RAISERROR ('Service purchase rejected: the booked room belongs to a different reservation.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END
END;
GO

/* ==================== triggers/member4_trigger.sql ==================== */

USE GSHG;
GO

/* ==========================================
   MEMBER 4 - TRIGGER
   Automatically calculate cancellation charge
   and update reservation status
   ========================================== */

CREATE OR ALTER TRIGGER dbo.trg_CalculateCancellationCharge
ON dbo.CANCELLATION
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    -- Calculate cancellation charge
    UPDATE C
    SET CancellationCharge =
        CASE
            -- Cancellation is within 48 hours before check-in
            WHEN DATEDIFF(
                MINUTE,
                I.CancellationDate,
                RoomInfo.FirstCheckIn
            ) BETWEEN 0 AND 2879
            THEN ISNULL(RoomInfo.FirstNightTotal, 0)

            -- No charge if cancellation is at least 48 hours earlier
            ELSE 0
        END
    FROM dbo.CANCELLATION AS C
    INNER JOIN inserted AS I
        ON C.CancellationID = I.CancellationID
    OUTER APPLY
    (
        SELECT
            -- Scheduled check-in = stay date + the hotel's standard check-in time (HOTEL.CheckInTime, R17)
            MIN(DATEADD(SECOND,
                        DATEDIFF(SECOND, CAST('00:00:00' AS TIME), H.CheckInTime),
                        CAST(RR.CheckInDate AS DATETIME2)))
                AS FirstCheckIn,

            SUM(
                RR.RoomCharge /
                NULLIF(
                    DATEDIFF(
                        DAY,
                        RR.CheckInDate,
                        RR.CheckOutDate
                    ),
                    0
                )
            ) AS FirstNightTotal

        FROM dbo.RESERVATION_ROOM AS RR
        INNER JOIN dbo.RESERVATION AS RS
            ON RR.ReservationID = RS.ReservationID
        INNER JOIN dbo.HOTEL AS H
            ON RS.HotelID = H.HotelID
        WHERE RR.ReservationID = I.ReservationID
    ) AS RoomInfo;

    -- Update reservation status
    UPDATE R
    SET ReservationStatus = 'Cancelled'
    FROM dbo.RESERVATION AS R
    INNER JOIN inserted AS I
        ON R.ReservationID = I.ReservationID;

END;
GO

/* ==================== triggers/member5_trigger.sql ==================== */
/*
 Member      : Member 5
 Item        : Trigger
 Purpose     : Stop overpayments and over-refunds
 Business rule supported : "Payments and refunds must be recorded so that the outstanding balance can be determined"
 Approach    : AFTER INSERT, UPDATE trigger on PAYMENT and AFTER INSERT, UPDATE, DELETE trigger on BILL_LINE.
                 For every bill touched by the statement (inserted and deleted) it works out
                 net paid = SUM(Payments) - SUM(Refunds)
               and rejects the change when
                 net paid is below 0 (a refund larger than what was paid), or
                 net paid is above the bill total (SUM of BILL_LINE.LineAmount).
               A bill must therefore have its lines (sp_GenerateFinalBill) before payments are recorded.
 Justification : The check compares aggregates of two other tables (PAYMENT and BILL_LINE), which a CHECK
                 constraint cannot do. Checking both sides of an UPDATE and guarding BILL_LINE changes
                 keeps the outstanding balance from becoming negative.
 Depends on  : PAYMENT, BILL_LINE
*/

USE GSHG;
GO

CREATE OR ALTER TRIGGER trg_ValidatePaymentBalance
ON PAYMENT
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM (
                SELECT BillID FROM inserted
                UNION                       -- include the old bill when a payment is moved
                SELECT BillID FROM deleted
             ) b
        CROSS APPLY (
            SELECT ISNULL(SUM(CASE WHEN p.PaymentType = 'Refund' THEN -p.PaymentAmount ELSE p.PaymentAmount END), 0) AS NetPaid
            FROM PAYMENT p WHERE p.BillID = b.BillID
        ) paid
        CROSS APPLY (
            SELECT ISNULL(SUM(bl.LineAmount), 0) AS BillTotal
            FROM BILL_LINE bl WHERE bl.BillID = b.BillID
        ) tot
        WHERE paid.NetPaid < 0
           OR paid.NetPaid > tot.BillTotal
    )
    BEGIN
        RAISERROR ('Payment rejected: net payments would be negative or would exceed the bill total.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END
END;
GO

-- Same invariant from the bill side: adding, changing or deleting a line must not
-- leave recorded net payments above the new bill total or below zero.
CREATE OR ALTER TRIGGER trg_ValidateBillLineBalance
ON BILL_LINE
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM (
                SELECT BillID FROM inserted
                UNION
                SELECT BillID FROM deleted
             ) b
        CROSS APPLY (
            SELECT ISNULL(SUM(CASE WHEN p.PaymentType = 'Refund' THEN -p.PaymentAmount ELSE p.PaymentAmount END), 0) AS NetPaid
            FROM PAYMENT p WHERE p.BillID = b.BillID
        ) paid
        CROSS APPLY (
            SELECT ISNULL(SUM(bl.LineAmount), 0) AS BillTotal
            FROM BILL_LINE bl WHERE bl.BillID = b.BillID
        ) tot
        WHERE paid.NetPaid < 0
           OR paid.NetPaid > tot.BillTotal
    )
    BEGIN
        RAISERROR ('Bill line rejected: net payments would be negative or would exceed the bill total.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END
END;
GO

/* ==================== data/seed_data.sql ==================== */
USE GSHG;
GO

-- 1. HOTEL                                              
INSERT INTO HOTEL
    (HotelName, Address, City, Country, Phone, Email, CheckInTime, CheckInDeadlineTime)
VALUES
('GSHG Kuala Lumpur', '12 Jalan Sultan Ismail', 'Kuala Lumpur', 'Malaysia', '+603-2201-1000', 'kl@gshg.example', '14:00', '18:00'),
('GSHG Singapore', '25 Orchard Road', 'Singapore', 'Singapore', '+65-6200-2000', 'sg@gshg.example', '14:00', '18:00'),
('GSHG Bangkok', '99 Sukhumvit Road', 'Bangkok', 'Thailand', '+66-2-555-3000', 'bkk@gshg.example', '14:00', '18:00'),
('GSHG Jakarta', '45 Jalan Sudirman', 'Jakarta', 'Indonesia', '+62-21-5555-4000', 'jkt@gshg.example', '14:00', '18:00');
GO


-- 2. ROOM_CATEGORY
INSERT INTO ROOM_CATEGORY
    (CategoryName, MaxOccupancy, Description)
VALUES
('Standard', 2, 'Standard room suitable for one or two guests'),
('Deluxe', 2, 'Larger room with upgraded facilities'),
('Family', 4, 'Room suitable for families'),
('Suite', 3, 'Premium suite with separate living area');
GO


-- 3. ROOM
INSERT INTO ROOM
    (HotelID, RoomCategoryID, RoomNumber, FloorNumber, IsAccessible)
VALUES
(1, 1, '101', 1, 0),
(1, 2, '201', 2, 1),
(1, 3, '301', 3, 0),
(1, 4, '401', 4, 0),
(2, 1, '101', 1, 0),
(2, 2, '202', 2, 0),
(2, 3, '303', 3, 1),
(2, 4, '404', 4, 0),
(3, 1, '101', 1, 0),
(3, 2, '201', 2, 0),
(3, 3, '301', 3, 0),
(3, 4, '401', 4, 0),
(4, 1, '101', 1, 0),
(4, 2, '201', 2, 0),
(4, 3, '301', 3, 0),
(4, 4, '401', 4, 0);
GO


-- 4. ROOM_RATE
INSERT INTO ROOM_RATE
    (HotelID, RoomCategoryID, RateDate, NightlyRate)
VALUES
(1, 1, '2026-10-01', 180.00),
(1, 2, '2026-10-01', 260.00),
(1, 3, '2026-10-01', 350.00),
(1, 4, '2026-10-01', 500.00),
(2, 1, '2026-10-01', 150.00),
(2, 2, '2026-10-01', 230.00),
(2, 3, '2026-10-01', 320.00),
(2, 4, '2026-10-01', 450.00),
(1, 1, '2026-11-01', 190.00),
(1, 2, '2026-11-01', 275.00),
(2, 1, '2026-11-01', 160.00),
(2, 2, '2026-11-01', 240.00),
(3, 1, '2026-10-01', 160.00),
(3, 2, '2026-10-01', 240.00),
(3, 3, '2026-10-01', 330.00),
(3, 4, '2026-10-01', 470.00),
(4, 1, '2026-10-01', 140.00),
(4, 2, '2026-10-01', 210.00),
(4, 3, '2026-10-01', 300.00),
(4, 4, '2026-10-01', 430.00);
GO


-- 5. GUEST
INSERT INTO GUEST
    (FirstName, LastName, DateOfBirth, Phone, Email, PassportNo)
VALUES
('Aiman', 'Rahman', '1998-04-12', '+6012-111-1001', 'aiman.rahman@example.com', 'A12345678'),
('Mei', 'Tan', '1995-08-23', '+6012-111-1002', 'mei.tan@example.com', 'B23456789'),
('Daniel', 'Lim', '1989-02-14', '+6012-111-1003', 'daniel.lim@example.com', 'C34567890'),
('Sofia', 'Garcia', '1992-11-30', '+6012-111-1004', 'sofia.garcia@example.com', 'D45678901'),
('Nur', 'Aisyah', '2001-06-05', '+6012-111-1005', 'nur.aisyah@example.com', 'E56789012'),
('Raj', 'Kumar', '1985-09-17', '+6012-111-1006', 'raj.kumar@example.com', 'F67890123'),
('Chloe', 'Wong', '2015-03-21', '+6012-111-1007', 'chloe.wong@example.com', 'G78901234'),
('Adam', 'Wong', '1987-12-09', '+6012-111-1008', 'adam.wong@example.com', 'H89012345'),
('Lily', 'Garcia', '2018-05-10', '+6012-111-1009', 'lily.garcia@example.com', 'I90123456'),   
('Leo',  'Garcia', '2025-06-01', '+6012-111-1010', 'leo.garcia@example.com',  'J01234567'),
('Somchai', 'Prasert', '1990-05-20', '+66-81-555-0101', 'somchai.prasert@example.com', 'T1234567'),
('Ayu', 'Lestari', '1993-09-14', '+62-812-555-0102', 'ayu.lestari@example.com', 'X2345678'),
('Emily', 'Carter', '1988-01-30', '+44-7700-900103', 'emily.carter@example.com', 'P3456789'),
('Arif', 'Lestari', '2016-08-02', NULL, NULL, 'X2345679');   
GO


-- 6. RATE_PLAN
INSERT INTO RATE_PLAN
(
    RatePlanName, CancellationHours, CancellationChargeRule,
    NoShowChargeRule, NoShowCharge
)
VALUES
('Flexible', 48, 'No charge when cancelled at least 48 hours before check-in; otherwise first night charge', 'Charge first night', NULL),
('Non-refundable', 0, 'No refund after booking confirmation', 'Charge full stay', NULL),
('Corporate', 24, 'Charge 50 percent of first night when cancelled within 24 hours', 'Charge first night', 180.00);
GO


-- 7. RESERVATION
INSERT INTO RESERVATION
(
    GuestID, HotelID, RatePlanID, ReservationDate, ReservationStatus
)
VALUES
(1, 1, 1, '2026-09-20T10:15:00', 'Checked Out'),
(2, 2, 1, '2026-10-15T14:30:00', 'Cancelled'),
(3, 1, 2, '2026-11-01T09:00:00', 'Cancelled'),
(4, 2, 1, '2026-09-25T16:20:00', 'Cancelled'),
(5, 2, 3, '2026-10-20T11:45:00', 'Checked Out'),
(3, 1, 2, '2026-11-02T10:00:00', 'Cancelled'),
(6, 1, 1, '2026-12-01T09:00:00', 'Cancelled'),
(8, 2, 1, '2026-10-10T10:00:00', 'Cancelled'),
(6, 2, 2, '2026-09-28T09:00:00', 'Cancelled'),
(8, 2, 3, '2026-10-28T09:00:00', 'Cancelled'),
(1, 1, 1, '2026-11-20T09:00:00', 'Cancelled'),
(4, 1, 1, '2026-11-10T09:30:00', 'Confirmed'),
(5, 2, 3, '2026-11-18T13:00:00', 'Confirmed'),
(2, 1, 1, '2026-12-05T16:45:00', 'Pending'),
(6, 1, 1, '2026-11-05T10:00:00', 'Confirmed'),
(8, 1, 1, '2026-11-12T11:00:00', 'Confirmed'),
(3, 2, 1, '2026-11-20T09:00:00', 'Checked In'),
(11, 3, 1, '2026-09-30T09:00:00', 'Checked Out'),
(13, 3, 3, '2026-11-25T10:00:00', 'Confirmed'),
(11, 3, 1, '2026-11-05T09:00:00', 'Cancelled'),
(12, 4, 1, '2026-10-02T11:00:00', 'Checked Out'),
(13, 4, 2, '2026-11-10T09:00:00', 'Cancelled'),
(12, 4, 1, '2026-12-20T15:00:00', 'Pending');
GO


-- 8. RESERVATION_ROOM
INSERT INTO RESERVATION_ROOM
(
    ReservationID, RoomID, RoomCategoryID, CheckInDate, CheckOutDate,
    ActualCheckIn, ActualCheckOut, RoomCharge, RequiresAccessibleRoom
)
VALUES
(1, 1, 1, '2026-10-05', '2026-10-08', '2026-10-05T14:10:00', '2026-10-08T11:00:00', 540.00, 0),
(1, 2, 2, '2026-10-05', '2026-10-08', '2026-10-05T14:20:00', '2026-10-08T11:05:00', 780.00, 1),
(2, 5, 1, '2026-12-10', '2026-12-12', NULL, NULL, 320.00, 0),
(3, 3, 3, '2026-11-04', '2026-11-07', NULL, NULL, 1050.00, 0),
(4, 6, 2, '2026-10-01', '2026-10-03', NULL, NULL, 460.00, 0),
(5, 7, 3, '2026-10-25', '2026-10-27', '2026-10-25T15:00:00', '2026-10-27T10:30:00', 640.00, 1),
(6, 1, 1, '2026-11-07', '2026-11-09', NULL, NULL, 380.00, 0),
(7, 2, 2, '2026-12-10', '2026-12-12', NULL, NULL, 550.00, 0),
(8, 8, 4, '2026-10-20', '2026-10-22', NULL, NULL, 900.00, 0),
(9, 5, 1, '2026-10-01', '2026-10-03', NULL, NULL, 300.00, 0),
(10, 6, 2, '2026-11-01', '2026-11-03', NULL, NULL, 480.00, 0),
(11, 3, 3, '2026-12-01', '2026-12-03', NULL, NULL, 700.00, 0),
(12, 4, 4, '2026-12-20', '2026-12-23', NULL, NULL, 1500.00, 0),
(13, 6, 2, '2026-12-15', '2026-12-17', NULL, NULL, 460.00, 0),
(14, 1, 1, '2027-01-10', '2027-01-12', NULL, NULL, 360.00, 0),
(15, 1, 1, '2026-11-15', '2026-11-17', NULL, NULL, 380.00, 0),
(16, 1, 1, '2026-12-01', '2026-12-03', NULL, NULL, 380.00, 0),
(17, 5, 1, '2026-12-28', '2026-12-30', '2026-12-28T15:10:00', NULL, 320.00, 0),
(18, 10, 2, '2026-10-12', '2026-10-15', '2026-10-12T14:20:00', '2026-10-15T10:50:00', 720.00, 0),
(19, 11, 3, '2026-12-18', '2026-12-21', NULL, NULL, 990.00, 0),
(20, 12, 4, '2026-11-20', '2026-11-22', NULL, NULL, 940.00, 0),
(21, 15, 3, '2026-10-16', '2026-10-19', '2026-10-16T14:40:00', '2026-10-19T10:30:00', 900.00, 0),
(22, 13, 1, '2026-11-28', '2026-11-30', NULL, NULL, 280.00, 0),
(23, 14, 2, '2027-01-05', '2027-01-08', NULL, NULL, 630.00, 0);
GO


-- 9. ROOM_OCCUPANT
INSERT INTO ROOM_OCCUPANT
    (ReservationRoomID, GuestID)
VALUES
(1, 1),
(2, 1),
(2, 2),
(3, 2),
(4, 3),
(4, 7),
(5, 4),
(6, 5),
(7, 3),
(8, 6),
(9, 8),
(10, 6),
(11, 8),
(12, 1),
(13, 4),
(13, 9),
(13, 10),
(14, 5),
(15, 2),
(16, 6),
(17, 8),
(18, 3),
(19, 11),
(20, 13),
(21, 11),
(22, 12),
(22, 14),
(23, 13),
(24, 12);
GO


-- 10. RESERVATION_CHANGE
INSERT INTO RESERVATION_CHANGE
(
    ReservationRoomID, ChangeDate, OriginalCheckInDate,
    OriginalCheckOutDate, NewCheckInDate, NewCheckOutDate,
    OriginalRoomCategoryID, NewRoomCategoryID, PriceDifference
)
VALUES
-- November change (reservation 2, cancelled later on 5 Nov)
(3, '2026-11-03T12:00:00', '2026-12-08', '2026-12-10',
 '2026-12-10', '2026-12-12', 1, 1, 0.00),

-- October change
(6, '2026-10-22T09:30:00', '2026-10-24', '2026-10-26',
 '2026-10-25', '2026-10-27', 2, 3, 180.00),

-- November change (reservation 6, cancelled later on 6 Nov)
(7, '2026-11-04T10:00:00', '2026-11-05', '2026-11-07',
 '2026-11-07', '2026-11-09', 1, 1, 0.00),

-- December change (reservation 19, Bangkok)
(20, '2026-12-01T10:00:00', '2026-12-15', '2026-12-18',
 '2026-12-18', '2026-12-21', 3, 3, 0.00);
GO


-- 11. CANCELLATION
INSERT INTO CANCELLATION
(
    ReservationID, CancellationDate, CancellationReason,
    CancellationCharge
)
VALUES
(3, '2026-11-03T18:00:00', 'Change of travel plans', 350.00),
(2, '2026-11-05T10:00:00', 'Change of travel plans', 0.00),
(6, '2026-11-06T14:00:00', 'Unexpected personal circumstances', 190.00),
(8, '2026-10-19T12:00:00', 'Change of travel plans', 450.00),
(20, '2026-11-19T10:00:00', 'Flight cancelled', 470.00);
GO


-- 12. NO_SHOW
INSERT INTO NO_SHOW
    (ReservationID, NoShowDate, NoShowCharge)
VALUES
(4,  '2026-10-01T18:30:00', 230.00),
(7,  '2026-12-10T18:30:00', 275.00),
(9,  '2026-10-01T18:30:00', 300.00),
(10, '2026-11-01T18:30:00', 180.00),
(11, '2026-12-01T18:30:00', 350.00),
(22, '2026-11-28T18:30:00', 280.00);
GO


-- 13. SERVICE
INSERT INTO SERVICE
    (ServiceName, ServiceType)
VALUES
('Breakfast', 'Food and Beverage'),
('Airport Transfer', 'Transportation'),
('Parking', 'Facility'),
('Spa Treatment', 'Wellness');
GO


-- 14. HOTEL_SERVICE
INSERT INTO HOTEL_SERVICE
    (HotelID, ServiceID, ChargingBasis, UnitPrice, IsActive)
VALUES
(1, 1, 'Per Person', 35.00, 1),
(1, 2, 'Per Reservation', 90.00, 1),
(1, 3, 'Per Room', 15.00, 1),
(2, 1, 'Per Person', 30.00, 1),
(2, 3, 'Per Room', 12.00, 1),
(2, 4, 'Per Person', 120.00, 1),
(3, 1, 'Per Person', 28.00, 1),
(3, 3, 'Per Room', 10.00, 1),
(4, 1, 'Per Person', 25.00, 1),
(4, 2, 'Per Reservation', 70.00, 1);
GO


-- 15. RESERVATION_SERVICE
INSERT INTO RESERVATION_SERVICE
(
    ReservationID, HotelServiceID, ReservationRoomID,
    PurchasedDateTime, Quantity, UnitPrice
)
VALUES
(1, 1, 1,    '2026-10-05T08:30:00', 2, 35.00),
(1, 2, NULL, '2026-10-05T12:00:00', 1, 90.00),
(5, 6, 6,    '2026-10-26T16:00:00', 1, 120.00),
(12, 1, 13,   '2026-12-20T08:00:00', 3, 35.00),
(12, 2, NULL, '2026-12-19T10:00:00', 1, 90.00),
(13, 6, 14,   '2026-12-16T15:00:00', 1, 120.00),
(13, 4, 14,   '2026-12-15T20:00:00', 2, 30.00),
(15, 1, 16,   '2026-11-15T08:30:00', 2, 35.00),
(15, 3, 16,   '2026-11-15T09:00:00', 1, 15.00),
(14, 3, 15,   '2026-12-06T10:00:00', 2, 15.00),
(18, 7, 19,   '2026-10-13T08:00:00', 3, 28.00),
(21, 9, 22,   '2026-10-17T08:00:00', 2, 25.00);
GO


-- 16. EXTRA_ITEM
INSERT INTO EXTRA_ITEM
    (ItemName, ItemType)
VALUES
('Extra Bed', 'Bedding'),
('Baby Cot', 'Bedding');
GO


-- 17. HOTEL_EXTRA_ITEM
INSERT INTO HOTEL_EXTRA_ITEM
    (HotelID, ExtraItemID, AvailableQuantity, UnitCharge)
VALUES
(1, 1, 5, 50.00),
(1, 2, 3, 20.00),
(2, 1, 4, 45.00),
(2, 2, 2, 15.00),
(3, 1, 3, 40.00),
(3, 2, 2, 15.00),
(4, 1, 3, 35.00),
(4, 2, 2, 12.00);
GO


-- 18. RESERVATION_ROOM_EXTRA
INSERT INTO RESERVATION_ROOM_EXTRA
    (ReservationRoomID, HotelExtraItemID, Quantity, UnitPrice)
VALUES
(4, 1, 1, 50.00),
(4, 2, 1, 20.00),
(6, 3, 1, 45.00);
GO


-- 19. ROOM_MAINTENANCE
INSERT INTO ROOM_MAINTENANCE
(
    RoomID, MaintenanceStartDate, ExpectedCompletionDate,
    ActualCompletionDate, MaintenanceReason, MaintenanceStatus
)
VALUES
(4, '2026-10-10T09:00:00', '2026-10-12T17:00:00', '2026-10-12T15:30:00', 'Air-conditioning repair', 'Completed'),
(8, '2026-11-20T08:00:00', '2026-11-25T18:00:00', NULL, 'Bathroom pipe replacement', 'In Progress'),
(3, '2026-09-01T09:00:00', '2026-09-02T17:00:00','2026-09-02T16:00:00', 'Door lock replacement', 'Completed'),
(3, '2026-12-23T08:00:00', '2027-01-05T17:00:00', NULL, 'Carpet replacement', 'In Progress'),
(2, '2027-01-15T09:00:00', '2027-01-17T17:00:00', NULL, 'Elevator access repair', 'Scheduled'),
(16, '2026-11-03T09:00:00', '2026-11-04T17:00:00', '2026-11-04T15:00:00', 'Plumbing inspection', 'Completed');
GO


-- 20. BILL
INSERT INTO BILL
    (ReservationID, BillDate, BillStatus)
VALUES
(1, '2026-10-08T11:15:00', 'Paid'),
(5, '2026-10-27T10:45:00', 'Partially Paid'),
(18, '2026-10-15T11:00:00', 'Paid'),
(21, '2026-10-19T10:45:00', 'Paid');
GO


-- 21. BILL_LINE
INSERT INTO BILL_LINE
(
    BillID, LineType, Description, Quantity, UnitPrice, LineAmount
)
VALUES
(1, 'Room', 'Standard room - 3 nights', 3, 180.00, 540.00),
(1, 'Room', 'Deluxe room - 3 nights', 3, 260.00, 780.00),
(1, 'Service', 'Breakfast for two', 2, 35.00, 70.00),
(1, 'Service', 'Airport transfer', 1, 90.00, 90.00),
(1, 'Discount', 'Promotional discount', 1, -50.00, -50.00),
(2, 'Room', 'Family room - 2 nights', 2, 320.00, 640.00),
(2, 'Service', 'Spa treatment', 1, 120.00, 120.00),
(2, 'Extra Item', 'Extra bed', 1, 45.00, 45.00),
(3, 'Room', 'Deluxe room - 3 nights', 3, 240.00, 720.00),
(3, 'Service', 'Breakfast', 3, 28.00, 84.00),
(4, 'Room', 'Family room - 3 nights', 3, 300.00, 900.00),
(4, 'Service', 'Breakfast for two', 2, 25.00, 50.00),
(4, 'Discount', 'Child reduced rate', 1, -90.00, -90.00);
GO


-- 22. PAYMENT
INSERT INTO PAYMENT
(
    BillID, PaymentDate, PaymentAmount,
    PaymentMethod, PaymentType, ReferenceNo
)
VALUES
(1, '2026-10-05T10:00:00', 800.00, 'Credit Card', 'Payment', 'GSHG-PAY-1001'),
(1, '2026-10-08T11:10:00', 630.00, 'Debit Card', 'Payment', 'GSHG-PAY-1002'),
(2, '2026-10-25T15:10:00', 500.00, 'Online Transfer', 'Payment', 'GSHG-PAY-1003'),
(2, '2026-10-27T10:40:00', 50.00, 'Credit Card', 'Refund', 'GSHG-REF-1004'),
(3, '2026-10-15T10:55:00', 804.00, 'Credit Card', 'Payment', 'GSHG-PAY-1005'),
(4, '2026-10-16T14:45:00', 500.00, 'Credit Card', 'Payment', 'GSHG-PAY-1006'),
(4, '2026-10-19T10:40:00', 360.00, 'Debit Card', 'Payment', 'GSHG-PAY-1007');
GO


-- PREVIEW THE DATA
SELECT * FROM HOTEL;
SELECT * FROM ROOM_CATEGORY;
SELECT * FROM ROOM;
SELECT * FROM ROOM_RATE;
SELECT * FROM GUEST;
SELECT * FROM RATE_PLAN;
SELECT * FROM RESERVATION;
SELECT * FROM RESERVATION_ROOM;
SELECT * FROM ROOM_OCCUPANT;
SELECT * FROM RESERVATION_CHANGE;
SELECT * FROM CANCELLATION;
SELECT * FROM NO_SHOW;
SELECT * FROM SERVICE;
SELECT * FROM HOTEL_SERVICE;
SELECT * FROM RESERVATION_SERVICE;
SELECT * FROM EXTRA_ITEM;
SELECT * FROM HOTEL_EXTRA_ITEM;
SELECT * FROM RESERVATION_ROOM_EXTRA;
SELECT * FROM ROOM_MAINTENANCE;
SELECT * FROM BILL;
SELECT * FROM BILL_LINE;
SELECT * FROM PAYMENT;
GO


-- VERIFY ROW COUNTS IN ALL 22 TABLES
SELECT 'HOTEL' AS TableName, COUNT(*) AS TotalRows FROM HOTEL
UNION ALL SELECT 'ROOM_CATEGORY', COUNT(*) FROM ROOM_CATEGORY
UNION ALL SELECT 'ROOM', COUNT(*) FROM ROOM
UNION ALL SELECT 'ROOM_RATE', COUNT(*) FROM ROOM_RATE
UNION ALL SELECT 'GUEST', COUNT(*) FROM GUEST
UNION ALL SELECT 'RATE_PLAN', COUNT(*) FROM RATE_PLAN
UNION ALL SELECT 'RESERVATION', COUNT(*) FROM RESERVATION
UNION ALL SELECT 'RESERVATION_ROOM', COUNT(*) FROM RESERVATION_ROOM
UNION ALL SELECT 'ROOM_OCCUPANT', COUNT(*) FROM ROOM_OCCUPANT
UNION ALL SELECT 'RESERVATION_CHANGE', COUNT(*) FROM RESERVATION_CHANGE
UNION ALL SELECT 'CANCELLATION', COUNT(*) FROM CANCELLATION
UNION ALL SELECT 'NO_SHOW', COUNT(*) FROM NO_SHOW
UNION ALL SELECT 'SERVICE', COUNT(*) FROM SERVICE
UNION ALL SELECT 'HOTEL_SERVICE', COUNT(*) FROM HOTEL_SERVICE
UNION ALL SELECT 'RESERVATION_SERVICE', COUNT(*) FROM RESERVATION_SERVICE
UNION ALL SELECT 'EXTRA_ITEM', COUNT(*) FROM EXTRA_ITEM
UNION ALL SELECT 'HOTEL_EXTRA_ITEM', COUNT(*) FROM HOTEL_EXTRA_ITEM
UNION ALL SELECT 'RESERVATION_ROOM_EXTRA', COUNT(*) FROM RESERVATION_ROOM_EXTRA
UNION ALL SELECT 'ROOM_MAINTENANCE', COUNT(*) FROM ROOM_MAINTENANCE
UNION ALL SELECT 'BILL', COUNT(*) FROM BILL
UNION ALL SELECT 'BILL_LINE', COUNT(*) FROM BILL_LINE
UNION ALL SELECT 'PAYMENT', COUNT(*) FROM PAYMENT;
GO

/* ==================== optimisation/member1_optimisation.sql ==================== */
/*
 Member      : Member 1
 Item        : Optimisation Strategy
 Purpose     : Speed up the room-availability search and the confirmed-reservation reports
               (M1-Q1, M1-Q2, M1-Q5, trg_ValidateRoomAssignment, sp_AssignAvailableRoom)
 Approach    : Filtered composite indexes. "Composite" means the index key has several columns, in the order the
               query searches them. "Filtered" means a WHERE clause keeps only the rows these queries can ever need.
 Justification : RESERVATION and RESERVATION_ROOM keep every past stay, so they grow for as long as the hotels run.
                 The front desk works with the small part that is still open. An index on that part stays small and
                 is quick to read.
                 Trade-off: each index takes space and adds a little work to inserts and updates, and SQL Server
                 can use a filtered index only when the query shows that it does not need the rows left out.
 Evidence    : tests/member1_benchmark.sql, 200,000 reservations. Pages read without and with the indexes:
               M1-Q1 71,783 -> 857, trigger overlap check 1,446 -> 3, M1-Q2 3,185 -> 682, M1-Q5 19,514 -> about 17,050.
               The filter itself halves M1-Q2: the same indexes without a filter need 1,392 pages.
               On the small seed data every table fits on one or two pages, so there is no visible difference there.
 Depends on  : RESERVATION_ROOM, RESERVATION
*/

USE GSHG;
GO

-- Required for filtered indexes
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- 0. Clean-up: remove the two unfiltered indexes of the earlier version
DROP INDEX IF EXISTS IX_RESERVATION_Hotel_Status    ON dbo.RESERVATION;
DROP INDEX IF EXISTS IX_ROOM_MAINTENANCE_Room_Dates ON dbo.ROOM_MAINTENANCE;
GO

-- 1. Overlap search for one room (M1-Q1, the trigger and the procedure)
--    Key: find the room first, then its stays that start before the requested
--    check-out.
--    Filter: a booking with no room yet cannot clash with another stay, so it
--    is left out.
DROP INDEX IF EXISTS IX_RESERVATION_ROOM_Room_StayDates
    ON dbo.RESERVATION_ROOM;
GO
CREATE NONCLUSTERED INDEX IX_RESERVATION_ROOM_Room_StayDates
ON dbo.RESERVATION_ROOM (RoomID, CheckInDate, CheckOutDate)
INCLUDE (ReservationID, ActualCheckOut)
WHERE RoomID IS NOT NULL;
GO

-- 2. Confirmed reservations of one hotel (M1-Q2, M1-Q5)
--    Filter: only confirmed reservations. Completed and cancelled ones, the
--    large majority over time, are left out.
DROP INDEX IF EXISTS IX_RESERVATION_Hotel_Confirmed ON dbo.RESERVATION;
GO
CREATE NONCLUSTERED INDEX IX_RESERVATION_Hotel_Confirmed
ON dbo.RESERVATION (HotelID, ReservationID)
INCLUDE (GuestID)
WHERE ReservationStatus = 'Confirmed';
GO

-- 3. Booked rooms of those reservations (M1-Q2, M1-Q5)
--    Filter: only lines with no actual check-out, so every completed stay is
--    left out. ActualCheckOut is also in INCLUDE, because SQL Server did not use
--    this index in the benchmark until the filtered column was stored in it.
DROP INDEX IF EXISTS IX_RESERVATION_ROOM_Open_Reservation
    ON dbo.RESERVATION_ROOM;
GO
CREATE NONCLUSTERED INDEX IX_RESERVATION_ROOM_Open_Reservation
ON dbo.RESERVATION_ROOM (ReservationID, RoomCategoryID)
INCLUDE (CheckInDate, CheckOutDate, ActualCheckOut)
WHERE ActualCheckOut IS NULL;
GO

/* ==================== optimisation/member2_optimisation.sql ==================== */
/*
 Member      : Member 2
 Item        : Optimisation Strategy
 Purpose     : Speed up the occupancy and guest demographic queries (M2-Q1 to M2-Q7)
 Business rule supported : High-performance retrieval for queries M2-Q1 through M2-Q7
 Approach    : Covering nonclustered indexes. Each index lists the columns its query reads in INCLUDE,
               so SQL Server answers from the index alone and never goes back to the table (no key lookups).
 Justification : The occupancy, date-overlap and age-classification queries read only a few columns from
                 large transactional tables. A covering index holds exactly those columns, so the query is
                 answered by an index seek or a narrow index scan instead of a full table scan plus lookups.
 Depends on  : RESERVATION_ROOM, ROOM_OCCUPANT, GUEST, RESERVATION
*/

USE GSHG;
GO

-- 1. Covering index on stay dates (Optimises M2-Q5, M2-Q6, M2-Q7)
-- Supports range scans and overlap predicates on CheckInDate and CheckOutDate;
-- every other column the queries read is in INCLUDE.
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes WHERE name = 'IX_RESERVATION_ROOM_StayDates' AND object_id = OBJECT_ID('dbo.RESERVATION_ROOM')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_RESERVATION_ROOM_StayDates
    ON dbo.RESERVATION_ROOM (CheckInDate, CheckOutDate)
    INCLUDE (ReservationID, RoomID, RoomCategoryID, ActualCheckIn, ActualCheckOut);
END
GO

-- 2. Covering index on guest date of birth (Optimises M2-Q2, M2-Q4, M2-Q5)
-- Age derivation and the Adult / Child / Infant classification read DateOfBirth plus the guest name
-- and contact columns, all of which are held in the index.
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes WHERE name = 'IX_GUEST_DateOfBirth' AND object_id = OBJECT_ID('dbo.GUEST')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_GUEST_DateOfBirth
    ON dbo.GUEST (DateOfBirth)
    INCLUDE (FirstName, LastName, Phone, Email);
END
GO

-- 3. Covering index on room occupants by guest (Optimises M2-Q1, M2-Q2, M2-Q5, M2-Q6)
-- UQ_ROOM_OCCUPANT (ReservationRoomID, GuestID) already indexes the room-to-guest direction,
-- so this index covers the opposite direction (guest -> reservation rooms) used by M2-Q1.
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes WHERE name = 'IX_ROOM_OCCUPANT_Guest' AND object_id = OBJECT_ID('dbo.ROOM_OCCUPANT')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_ROOM_OCCUPANT_Guest
    ON dbo.ROOM_OCCUPANT (GuestID)
    INCLUDE (ReservationRoomID);
END
GO

-- 4. Covering index on reservation status (Optimises M2-Q1, M2-Q5, M2-Q7)
-- Isolates 'Checked Out' stays for guest frequency analysis and active stays for census queries;
-- GuestID, RatePlanID and ReservationDate are included so no lookup into RESERVATION is needed.
IF NOT EXISTS (
    SELECT 1 FROM sys.indexes WHERE name = 'IX_RESERVATION_Status' AND object_id = OBJECT_ID('dbo.RESERVATION')
)
BEGIN
    CREATE NONCLUSTERED INDEX IX_RESERVATION_Status
    ON dbo.RESERVATION (ReservationStatus)
    INCLUDE (GuestID, RatePlanID, ReservationDate);
END
GO

/* ==================== optimisation/member3_optimisation.sql ==================== */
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

/* ==================== optimisation/member4_optimisation.sql ==================== */
/*
 Member      : Member 4
 Item        : Optimisation Strategy
 Purpose     : Remove the RESERVATION join from the cancellation and no-show reports (M4-Q4, M4-Q5)
 Approach    : Duplicating a foreign key in a 1:* relationship to reduce joins (W10 denormalisation technique).
               HotelID is copied from RESERVATION into CANCELLATION and NO_SHOW.
 Justification : A hotel report on cancellations or no-shows needs the hotel, but CANCELLATION and NO_SHOW only
                 reference the reservation, so every hotel report had to join CANCELLATION -> RESERVATION -> HOTEL.
                 With HotelID stored in the child table the join becomes CANCELLATION -> HOTEL, one join fewer.
                 This is a deliberate departure from 3NF (HotelID depends on ReservationID, not on the key of
                 CANCELLATION), so it has to be kept consistent. Two AFTER INSERT triggers fill HotelID from
                 RESERVATION, and a hotel cannot change on an existing reservation, so the copy cannot go stale.
                 Trade-off: extra column and FK per table, one small trigger per table, slightly slower inserts.
 Depends on  : CANCELLATION, NO_SHOW, RESERVATION, HOTEL
*/

USE GSHG;
GO

-- 1. Clean-up: remove the four indexes of the earlier index-only version
DROP INDEX IF EXISTS IX_CANCELLATION_Date_Reservation ON dbo.CANCELLATION;
DROP INDEX IF EXISTS IX_RESERVATION_CHANGE_Date       ON dbo.RESERVATION_CHANGE;
DROP INDEX IF EXISTS IX_NO_SHOW_Date_Reservation      ON dbo.NO_SHOW;
DROP INDEX IF EXISTS IX_RESERVATION_Guest             ON dbo.RESERVATION;
GO

-- 2. Add the duplicated foreign key columns
IF COL_LENGTH('dbo.CANCELLATION', 'HotelID') IS NULL
    ALTER TABLE dbo.CANCELLATION ADD HotelID INT NULL;
GO
IF COL_LENGTH('dbo.NO_SHOW', 'HotelID') IS NULL
    ALTER TABLE dbo.NO_SHOW ADD HotelID INT NULL;
GO

-- 3. Fill the existing rows from RESERVATION
UPDATE C SET C.HotelID = R.HotelID
FROM dbo.CANCELLATION AS C
JOIN dbo.RESERVATION AS R ON R.ReservationID = C.ReservationID
WHERE C.HotelID IS NULL;

UPDATE NS SET NS.HotelID = R.HotelID
FROM dbo.NO_SHOW AS NS
JOIN dbo.RESERVATION AS R ON R.ReservationID = NS.ReservationID
WHERE NS.HotelID IS NULL;
GO

-- 4. Foreign keys to HOTEL
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_CANCELLATION_HOTEL')
    ALTER TABLE dbo.CANCELLATION
    ADD CONSTRAINT FK_CANCELLATION_HOTEL FOREIGN KEY (HotelID) REFERENCES dbo.HOTEL(HotelID);
GO
IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_NO_SHOW_HOTEL')
    ALTER TABLE dbo.NO_SHOW
    ADD CONSTRAINT FK_NO_SHOW_HOTEL FOREIGN KEY (HotelID) REFERENCES dbo.HOTEL(HotelID);
GO

-- 5. Keep the copy consistent: fill HotelID automatically on every new row
CREATE OR ALTER TRIGGER dbo.trg_CancellationSetHotel
ON dbo.CANCELLATION
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE C SET C.HotelID = R.HotelID
    FROM dbo.CANCELLATION AS C
    JOIN inserted AS I ON I.CancellationID = C.CancellationID
    JOIN dbo.RESERVATION AS R ON R.ReservationID = C.ReservationID;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_NoShowSetHotel
ON dbo.NO_SHOW
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE NS SET NS.HotelID = R.HotelID
    FROM dbo.NO_SHOW AS NS
    JOIN inserted AS I ON I.NoShowID = NS.NoShowID
    JOIN dbo.RESERVATION AS R ON R.ReservationID = NS.ReservationID;
END;
GO

-- 6. Check: the copy must match RESERVATION for every row (expect 0 and 0)
SELECT
    (SELECT COUNT(*) FROM dbo.CANCELLATION C JOIN dbo.RESERVATION R ON R.ReservationID = C.ReservationID
      WHERE ISNULL(C.HotelID, -1) <> R.HotelID)  AS CancellationMismatches,
    (SELECT COUNT(*) FROM dbo.NO_SHOW NS JOIN dbo.RESERVATION R ON R.ReservationID = NS.ReservationID
      WHERE ISNULL(NS.HotelID, -1) <> R.HotelID) AS NoShowMismatches;
GO

/* ==================== optimisation/member5_optimisation.sql ==================== */
/*
 Member      : Member 5
 Item        : Optimisation Strategy
 Purpose     : Keep the payment history manageable as it grows (M5-Q1, Q2, Q5, sp_GenerateFinalBill,
               trg_ValidatePaymentBalance, which all read PAYMENT)
 Approach    : Horizontal partitioning (W10 technique). PAYMENT is split into monthly partitions by PaymentDate
               using a partition function and a partition scheme. All rows stay in one logical table; no query
               has to change.
 Justification : PAYMENT is the table that grows fastest (every payment and refund adds a row, forever) and it is
                 mostly read by date. With partitioning, a query that filters on PaymentDate reads only the
                 partitions that hold those months (partition elimination), old months can be archived or
                 maintained separately, and index maintenance can be done per partition.
                 Trade-off: the partitioning column must be part of the clustered key, so the clustered index is
                 (PaymentDate, PaymentID) and the primary key on PaymentID becomes NONCLUSTERED. With the small
                 seed data the speed-up is small; the benefit appears as the table grows.
 Depends on  : PAYMENT
*/

USE GSHG;
GO

SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

-- 0. Clean-up: remove the index-only version of this script (covering and filtered indexes)
DROP INDEX IF EXISTS IX_BILL_LINE_Bill_Type    ON dbo.BILL_LINE;
DROP INDEX IF EXISTS IX_ROOM_MAINTENANCE_Open  ON dbo.ROOM_MAINTENANCE;
GO

-- 0b. Support BILL_LINE lookups by bill (trg_ValidateBillLineBalance, trg_ValidatePaymentBalance, Q1/Q2/Q6)
DROP INDEX IF EXISTS IX_BILL_LINE_Bill ON dbo.BILL_LINE;
GO
CREATE NONCLUSTERED INDEX IX_BILL_LINE_Bill
ON dbo.BILL_LINE (BillID)
INCLUDE (LineType, LineAmount);
GO

-- 1. Partition function: one partition per month (RANGE RIGHT = the boundary date starts a new partition)
--    P1: before 2026-10-01 | P2: Oct 2026 | P3: Nov 2026 | P4: Dec 2026
--    P5: Jan 2027 | P6: Feb 2027 | P7: 2027-03-01 onward
IF NOT EXISTS (SELECT 1 FROM sys.partition_functions WHERE name = 'pf_PaymentMonth')
    CREATE PARTITION FUNCTION pf_PaymentMonth (DATETIME2)
    AS RANGE RIGHT FOR VALUES ('2026-10-01', '2026-11-01', '2026-12-01',
                               '2027-01-01', '2027-02-01', '2027-03-01');
GO

-- 2. Partition scheme: maps the partitions to a filegroup (all on PRIMARY here)
IF NOT EXISTS (SELECT 1 FROM sys.partition_schemes WHERE name = 'ps_PaymentMonth')
    CREATE PARTITION SCHEME ps_PaymentMonth
    AS PARTITION pf_PaymentMonth ALL TO ([PRIMARY]);
GO

-- 3. Move PAYMENT onto the scheme (runs once; nothing references PAYMENT, so the primary key can be replaced)
IF NOT EXISTS (
    SELECT 1
    FROM sys.indexes AS i
    JOIN sys.partition_schemes AS ps ON ps.data_space_id = i.data_space_id
    WHERE i.object_id = OBJECT_ID('dbo.PAYMENT') AND i.index_id = 1
)
BEGIN
    SET XACT_ABORT ON;
    BEGIN TRANSACTION;

    -- 3a. Drop the existing clustered primary key (its name is system-generated, so look it up)
    DECLARE @pk SYSNAME, @sql NVARCHAR(MAX);
    SELECT @pk = name FROM sys.key_constraints
    WHERE parent_object_id = OBJECT_ID('dbo.PAYMENT') AND type = 'PK';
    IF @pk IS NOT NULL
    BEGIN
        SET @sql = N'ALTER TABLE dbo.PAYMENT DROP CONSTRAINT ' + QUOTENAME(@pk);
        EXEC sp_executesql @sql;
    END

    -- 3b. Clustered index on the partition scheme; the partitioning column is in the key
    CREATE UNIQUE CLUSTERED INDEX CIX_PAYMENT_Date_ID
    ON dbo.PAYMENT (PaymentDate, PaymentID)
    ON ps_PaymentMonth (PaymentDate);

    -- 3c. Keep PaymentID unique with a nonclustered primary key
    ALTER TABLE dbo.PAYMENT
    ADD CONSTRAINT PK_PAYMENT PRIMARY KEY NONCLUSTERED (PaymentID) ON [PRIMARY];

    COMMIT TRANSACTION;
END
GO

-- 4. Payments by bill, aligned with the partitions (Q1, Q2, Q5, trg_ValidatePaymentBalance)
DROP INDEX IF EXISTS IX_PAYMENT_Bill ON dbo.PAYMENT;
GO
CREATE NONCLUSTERED INDEX IX_PAYMENT_Bill
ON dbo.PAYMENT (BillID)
INCLUDE (PaymentAmount, PaymentType)
ON ps_PaymentMonth (PaymentDate);
GO

-- 5. Verify: rows per partition (seed data: 7 payments, all in October 2026 = partition 2)
SELECT p.partition_number,
       p.rows,
       CASE WHEN p.partition_number = 1 THEN NULL
            ELSE CAST(rv.value AS DATETIME2) END AS FromDate_Inclusive
FROM sys.partitions AS p
JOIN sys.indexes AS i ON i.object_id = p.object_id AND i.index_id = p.index_id
LEFT JOIN sys.partition_functions AS pf ON pf.name = 'pf_PaymentMonth'
LEFT JOIN sys.partition_range_values AS rv
       ON rv.function_id = pf.function_id AND rv.boundary_id = p.partition_number - 1
WHERE p.object_id = OBJECT_ID('dbo.PAYMENT') AND i.name = 'CIX_PAYMENT_Date_ID'
ORDER BY p.partition_number;
GO

-- 6. Verify: which partition each payment is stored in
SELECT PaymentID, BillID, PaymentDate,
       $PARTITION.pf_PaymentMonth(PaymentDate) AS PartitionNumber
FROM dbo.PAYMENT
ORDER BY PaymentDate;
GO

-- 7. Partition elimination demo: turn on "Include Actual Execution Plan" (Ctrl+M) and run.
--    The Clustered Index Seek / Scan properties show "Actual Partition Count = 1" (only the October partition is read).
SELECT PaymentID, BillID, PaymentAmount
FROM dbo.PAYMENT
WHERE PaymentDate >= '2026-10-01' AND PaymentDate < '2026-11-01';
GO

/* Maintenance (not run): add the next month before payments arrive for it
   ALTER PARTITION SCHEME ps_PaymentMonth NEXT USED [PRIMARY];
   ALTER PARTITION FUNCTION pf_PaymentMonth() SPLIT RANGE ('2027-02-01');
*/
GO
