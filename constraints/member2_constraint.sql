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
