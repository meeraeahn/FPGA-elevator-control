`timescale 1ns/1ps

module queue_tb;
    reg clock = 0;
    reg reset = 0;
    reg newreqvalid = 0, reqaccepted = 0, pickupvalid = 0;
    reg newreqPlayer = 0;
    wire boardingPlayer;
    reg pickupPrimary = 0, pickupUp = 1;
    reg [2:0] newcurr = 0, dest = 0, pickupfloor = 0;
    reg [1:0] pickupSeats = 3;
    wire outreqvalid, newreqready;
    wire [2:0] outcurr;
    wire [1:0] boardingCount;
    wire [8:0] boardingDest;
    wire [7:0] waitingUp, waitingDown, firstUp;
    wire [31:0] waitingCounts;

    queue dut (
        .clock(clock), .reset(reset), .newcurr(newcurr), .dest(dest),
        .newreqvalid(newreqvalid), .newreqPlayer(newreqPlayer), .newreqready(newreqready),
        .reqaccepted(reqaccepted), .outcurr(outcurr), .outreqvalid(outreqvalid),
        .pickupvalid(pickupvalid), .pickupfloor(pickupfloor),
        .pickupPrimary(pickupPrimary), .pickupUp(pickupUp), .pickupSeats(pickupSeats),
        .boardingCount(boardingCount), .boardingDest(boardingDest), .boardingPlayer(boardingPlayer),
        .waitingUp(waitingUp), .waitingDown(waitingDown), .firstUp(firstUp),
        .waitingCounts(waitingCounts)
    );

    always #10 clock = ~clock;

    task enqueue;
        input [2:0] fromFloor, toFloor;
        begin
            @(negedge clock);
            newcurr = fromFloor;
            dest = toFloor;
            newreqvalid = 1;
            @(negedge clock);
            newreqvalid = 0;
        end
    endtask

    initial begin
        repeat (2) @(negedge clock);
        reset = 1;

        enqueue(3, 6);
        enqueue(3, 1);
        enqueue(3, 5);
        enqueue(3, 7);
        enqueue(3, 4);
        enqueue(2, 7);
        if (!outreqvalid || outcurr != 3 || !firstUp[3])
            $fatal(1, "Expected floor 3 to dispatch first");

        reqaccepted = 1;
        @(negedge clock);
        reqaccepted = 0;
        if (outcurr != 2 || !waitingUp[3] || !waitingDown[3])
            $fatal(1, "Reservation should prevent duplicate dispatch and allow on-route pickup");

        pickupfloor = 3;
        pickupPrimary = 1;
        pickupvalid = 1;
        newcurr = 3;
        dest = 0;
        newreqvalid = 1;
        #1;
        if (boardingCount != 3 || boardingDest != {3'd7, 3'd5, 3'd6})
            $fatal(1, "Expected the first three up riders");
        @(negedge clock);
        pickupvalid = 0;
        pickupPrimary = 0;
        newreqvalid = 0;
        #1;
        if (waitingCounts[15:12] != 3 || !waitingDown[3] || !waitingUp[3] ||
            firstUp[3] || outcurr != 3)
            $fatal(1, "Expected opposite-direction, overflow, and new riders to remain");

        pickupfloor = 2;
        pickupSeats = 1;
        pickupvalid = 1;
        #1;
        if (boardingCount != 1 || boardingDest[2:0] != 7)
            $fatal(1, "Expected the opportunistic pickup at floor 2");
        @(negedge clock);
        pickupvalid = 0;
        #1;
        if (waitingCounts[11:8] != 0 || outcurr != 3)
            $fatal(1, "Expected floor 2 to be removed from the dispatch queue");

        reset = 0;
        @(negedge clock);
        reset = 1;
        enqueue(2, 6);
        enqueue(3, 5);
        newreqPlayer = 1;
        enqueue(3, 6);
        newreqPlayer = 0;
        enqueue(3, 7);
        if (outcurr != 2 || waitingCounts[15:12] != 2)
            $fatal(1, "Player should share dispatch priority and stay out of the NPC count");

        pickupfloor = 3;
        pickupSeats = 1;
        pickupUp = 1;
        pickupvalid = 1;
        #1;
        if (boardingPlayer || boardingCount != 1 || boardingDest[2:0] != 5)
            $fatal(1, "Older NPC should get the first available seat");
        @(negedge clock);
        #1;
        if (!boardingPlayer || boardingCount != 0)
            $fatal(1, "Player should board before the newer NPC");
        @(negedge clock);
        pickupvalid = 0;

        newreqPlayer = 1;
        enqueue(4, 4);
        newreqPlayer = 0;
        enqueue(4, 1);
        pickupfloor = 4;
        pickupPrimary = 1;
        pickupUp = 0;
        pickupSeats = 3;
        pickupvalid = 1;
        #1;
        if (!boardingPlayer || boardingCount != 0)
            $fatal(1, "A same-floor player request should board without taking NPCs along");

        $display("PASS: queue direction, capacity, reservation, simultaneous enqueue, and player ordering");
        $finish;
    end
endmodule
