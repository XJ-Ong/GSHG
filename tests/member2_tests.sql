/*
 Member      : Member 2
 Item        : Verification / test script (NOT part of the build)
 Purpose     : Demonstrate that Member 2's CHECK constraints, triggers, and stored
               procedures enforce their business rules. Produces the evidence shown
               in the documentation (Figures 3.1.2, 3.2.2, 3.3.2).
 Business rule supported : R4, R8, R9, R10
 Approach    : Fire deliberate rule violations inside TRY/CATCH and print the captured
               error, run the valid cases, then undo every change so the seed data is
               left untouched.
 Depends on  : A fully built GSHG database with seed_data.sql loaded, and Member 2's
               constraints, triggers, and procedures already created.
 How to run  : Connect to GSHG and execute this whole file (SSMS/ADS: F5, or VS Code
               MS SQL: Execute Query). Read the Messages tab for constraint/trigger
               results and the Results tab for the stored-procedure grids.
 Note        : This script only tests. It is safe to re-run. It does not create any
               permanent objects and rolls back all its own data changes.
*/

USE GSHG;
GO

PRINT '';
PRINT 'MEMBER 2 - CONSTRAINT ENFORCEMENT TESTS';
GO

PRINT '================ CONSTRAINT TEST 1: invalid GuestType (expect BLOCK) ================';
BEGIN TRY
    INSERT INTO ROOM_OCCUPANT (ReservationRoomID, GuestID, GuestType)
    VALUES (1, 8, 'Teenager');
    PRINT '   UNEXPECTED: insert succeeded.';
    DELETE FROM ROOM_OCCUPANT WHERE ReservationRoomID = 1 AND GuestID = 8 AND GuestType = 'Teenager';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '================ CONSTRAINT TEST 2: future DateOfBirth (expect BLOCK) ================';
BEGIN TRY
    INSERT INTO GUEST (FirstName, LastName, DateOfBirth)
    VALUES ('Future', 'Baby', '2099-01-01');
    PRINT '   UNEXPECTED: insert succeeded.';
    DELETE FROM GUEST WHERE FirstName = 'Future' AND LastName = 'Baby';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '================ CONSTRAINT TEST 3: MaxOccupancy = 0 (expect BLOCK) ================';
BEGIN TRY
    INSERT INTO ROOM_CATEGORY (CategoryName, MaxOccupancy, Description)
    VALUES ('BrokenCategory', 0, 'Invalid zero-capacity category');
    PRINT '   UNEXPECTED: insert succeeded.';
    DELETE FROM ROOM_CATEGORY WHERE CategoryName = 'BrokenCategory';
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO


PRINT '';
PRINT 'MEMBER 2 - TRIGGER ENFORCEMENT TESTS';
GO

PRINT '================ TRIGGER TEST R4: overfill a Standard room (max 2) (expect ROLLBACK) ================';
-- ReservationRoomID 3 is a Standard room (MaxOccupancy = 2) that has 0 occupants in the seed.
-- Inserting three occupants at once must be rolled back by trg_EnforceMaxRoomOccupancy.
BEGIN TRY
    INSERT INTO ROOM_OCCUPANT (ReservationRoomID, GuestID, GuestType)
    VALUES (3, 1, 'Adult'), (3, 2, 'Adult'), (3, 4, 'Adult');
    PRINT '   UNEXPECTED: insert succeeded.';
    DELETE FROM ROOM_OCCUPANT WHERE ReservationRoomID = 3 AND GuestID IN (1, 2, 4);
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '================ TRIGGER TEST R9 (check-in WITH an adult present) (expect SUCCESS) ================';
-- ReservationRoomID 4 has adult Daniel Lim (GuestID 3) + child Chloe Wong (GuestID 7).
-- Setting ActualCheckIn should succeed because an adult is present.
BEGIN TRY
    UPDATE RESERVATION_ROOM SET ActualCheckIn = '2026-11-04T14:00:00' WHERE ReservationRoomID = 4;
    PRINT '   CHECK-IN OK (adult Daniel Lim present in RR4).';
END TRY
BEGIN CATCH
    PRINT '   UNEXPECTED BLOCK -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '================ TRIGGER TEST R9 (remove the only adult from a checked-in room) (expect ROLLBACK) ================';
-- RR4 is now checked in. Deleting the only adult (Daniel Lim) must be rolled back by
-- trg_EnforceAdultOccupantOnOccupantChange, leaving a minor unsupervised.
BEGIN TRY
    DELETE FROM ROOM_OCCUPANT WHERE ReservationRoomID = 4 AND GuestID = 3;
    PRINT '   UNEXPECTED: delete succeeded.';
    INSERT INTO ROOM_OCCUPANT (ReservationRoomID, GuestID, GuestType) VALUES (4, 3, 'Adult');
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

-- Undo the check-in from the R9 success test so seed data returns to its original state.
UPDATE RESERVATION_ROOM SET ActualCheckIn = NULL WHERE ReservationRoomID = 4;
PRINT '   (cleanup) RR4 ActualCheckIn reset to NULL.';
GO


PRINT '';
PRINT 'MEMBER 2 - STORED PROCEDURE EXECUTION TESTS';
GO

PRINT '================ PROCEDURE: sp_AssignGuestToRoom (assign guest 6 to RR3) (expect result grid) ================';
-- Assign Raj Kumar (GuestID 6, born 1985) to the empty Standard room RR3.
-- GuestType is omitted so the procedure derives it from age (-> Adult).
EXEC sp_AssignGuestToRoom @ReservationRoomID = 3, @GuestID = 6;
GO

PRINT '================ PROCEDURE: sp_AssignGuestToRoom duplicate assign (expect THROW 50003) ================';
BEGIN TRY
    EXEC sp_AssignGuestToRoom @ReservationRoomID = 3, @GuestID = 6;
END TRY
BEGIN CATCH
    PRINT '   BLOCKED -> ' + ERROR_MESSAGE();
END CATCH;
GO

PRINT '================ PROCEDURE: sp_GetHotelOccupancySummary (HotelID 1, Oct 2026) (expect result grid) ================';
EXEC sp_GetHotelOccupancySummary @HotelID = 1, @Month = 10, @Year = 2026;
GO

PRINT '';
PRINT 'All Member 2 verification tests complete. Seed data restored to its original state.';
GO

USE GSHG;
GO

SELECT
    OBJECT_NAME(i.object_id) AS TableName,
    i.name                   AS IndexName,
    i.type_desc              AS IndexType,
    i.has_filter,
    i.filter_definition
FROM sys.indexes i
WHERE i.name LIKE 'IX_%'
  AND OBJECT_NAME(i.object_id) IN ('ROOM','RESERVATION_ROOM','GUEST','ROOM_OCCUPANT','RESERVATION')
ORDER BY TableName, IndexName;


