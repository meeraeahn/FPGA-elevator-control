// Keep each floor's passengers in arrival order and dispatch the oldest
// waiting floor that has no car assigned to its initial pickup.
module queue (
    input clock, reset, newreqvalid, newreqPlayer, reqaccepted,
    input [2:0] newcurr, dest,
    output newreqready,
    output reg outreqvalid,
    output reg [2:0] outcurr,
    input pickupvalid, pickupPrimary, pickupUp,
    input [2:0] pickupfloor,
    input [1:0] pickupSeats,
    output reg [1:0] boardingCount,
    output reg [8:0] boardingDest,
    output reg boardingPlayer,
    output [7:0] waitingUp, waitingDown, firstUp,
    output [31:0] waitingCounts
);
    reg [3:0] count [0:7];
    reg [26:0] destinations [0:7];
    reg [8:0] players [0:7];
    reg [7:0] reserved;
    reg [7:0] older [0:7];
    wire [7:0] available;

    genvar floor;
    generate for (floor = 0; floor < 8; floor = floor + 1) begin : floor_status
        wire [8:0] up, down;
        assign waitingCounts[4*floor +: 4] = count[floor] - {3'b0, |players[floor]};
        assign available[floor] = count[floor] != 0 && !reserved[floor];
        assign firstUp[floor] = destinations[floor][2:0] > floor;
        genvar passenger;
        for (passenger = 0; passenger < 9; passenger = passenger + 1) begin : directions
            wire [2:0] destination = destinations[floor][3*passenger +: 3];
            assign up[passenger] = passenger < count[floor] && destination > floor;
            assign down[passenger] = passenger < count[floor] && destination < floor;
        end
        assign waitingUp[floor] = |up;
        assign waitingDown[floor] = |down;
    end endgenerate

    integer candidate;
    always @* begin
        outreqvalid = |available;
        outcurr = 0;
        for (candidate = 0; candidate < 8; candidate = candidate + 1)
            if (available[candidate] && !(|(older[candidate] & available)))
                outcurr = candidate[2:0];
    end

    wire sameFloorPlayerPickup = pickupPrimary && players[pickupfloor][0] &&
                                destinations[pickupfloor][2:0] == pickupfloor;
    reg [26:0] remainingDest;
    reg [8:0] remainingPlayers;
    reg [1:0] seatsUsed;
    reg [3:0] remainingCount;
    reg [2:0] passengerDest;
    integer passenger;
    reg eligible;
    always @* begin
        boardingCount = 0;
        boardingDest = 0;
        boardingPlayer = 0;
        seatsUsed = 0;
        remainingCount = 0;
        remainingDest = 0;
        remainingPlayers = 0;
        for (passenger = 0; passenger < 9; passenger = passenger + 1) begin
            passengerDest = destinations[pickupfloor][3*passenger +: 3];
            if (sameFloorPlayerPickup)
                eligible = passenger == 0;
            else if (pickupUp)
                eligible = passengerDest > pickupfloor;
            else
                eligible = passengerDest < pickupfloor;
            if (passenger < count[pickupfloor]) begin
                if (pickupvalid && seatsUsed < pickupSeats && eligible) begin
                    seatsUsed = seatsUsed + 2'd1;
                    if (players[pickupfloor][passenger]) begin
                        boardingPlayer = 1;
                    end else begin
                        boardingDest[3*boardingCount +: 3] = passengerDest;
                        boardingCount = boardingCount + 2'd1;
                    end
                end else begin
                    remainingDest[3*remainingCount +: 3] = passengerDest;
                    remainingPlayers[remainingCount] = players[pickupfloor][passenger];
                    remainingCount = remainingCount + 4'd1;
                end
            end
        end
    end

    wire sameFloor = pickupvalid && pickupfloor == newcurr;
    reg [3:0] enqueueSlot, queueCapacity;
    reg queuedPlayer;
    always @* begin
        if (sameFloor) begin
            enqueueSlot = remainingCount;
            queuedPlayer = |remainingPlayers;
        end else begin
            enqueueSlot = count[newcurr];
            queuedPlayer = |players[newcurr];
        end

        // Keep eight NPC spots even when the player joins the same floor's queue.
        if (newreqPlayer || queuedPlayer)
            queueCapacity = 4'd9;
        else
            queueCapacity = 4'd8;
    end
    assign newreqready = enqueueSlot < queueCapacity;
    wire enqueue = newreqvalid && newreqready;
    wire newFloor = enqueue && enqueueSlot == 0;

    integer index;
    always @(posedge clock) begin
        if (!reset) begin
            reserved <= 0;
            for (index = 0; index < 8; index = index + 1) begin
                count[index] <= 0;
                destinations[index] <= 0;
                players[index] <= 0;
                older[index] <= 0;
            end
        end else begin
            if (reqaccepted && outreqvalid)
                reserved[outcurr] <= 1'b1;
            if (pickupvalid && pickupPrimary)
                reserved[pickupfloor] <= 1'b0;

            for (index = 0; index < 8; index = index + 1) begin
                if (pickupvalid && pickupfloor == index) begin
                    count[index] <= remainingCount;
                    destinations[index] <= remainingDest;
                    players[index] <= remainingPlayers;
                end
                if (enqueue && newcurr == index) begin
                    count[index] <= enqueueSlot + 4'd1;
                    if (sameFloor) begin
                        destinations[index] <= remainingDest |
                            ({24'd0, dest} << (3*enqueueSlot));
                        players[index] <= remainingPlayers | ({8'd0, newreqPlayer} << enqueueSlot);
                    end else begin
                        destinations[index][3*enqueueSlot +: 3] <= dest;
                        players[index][enqueueSlot] <= newreqPlayer;
                    end
                end
                // Track relative age without a timestamp that can wrap.
                if (newFloor) begin
                    if (newcurr == index)
                        older[index] <= 8'hff & ~(8'b1 << newcurr);
                    else
                        older[index][newcurr] <= 1'b0;
                end
            end
        end
    end
endmodule
