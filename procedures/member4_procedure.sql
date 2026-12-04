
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
