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
