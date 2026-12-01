module elevator_trip #(
    parameter [25:0] PICKUP_CYCLES = 26'd50_000_000,
    parameter [25:0] EXIT_CYCLES = 26'd50_000_000
) (
    input clock, reset,
    input assigned, assignedPlayer,
    input [2:0] assignedFloor, currentFloor,
    input carBusy,
    input playerWaiting,
    input [2:0] playerFloor, playerDestination,
    input [7:0] waitingUp, waitingDown, firstUp, waitingFloors,
    output reserved, pickupWanted, pickupPrimary, pickupUp, pickupPlayer,
    output [1:0] pickupSeats,
    input pickupGranted,
    input [1:0] boardingCount,
    input [8:0] boardingDest,
    output playerBoard,
    output reg carMove,
    output reg [2:0] carTarget,
    output reg [3:0] npcRiders,
    output reg [2:0] npcExitFloor,
    output reg [1:0] npcExitCount
);
    localparam [2:0] IDLE = 0, APPROACH = 1, PICKUP = 2, BOARDING = 3,
                     DEPART = 4, TRAVEL = 5;
    reg [2:0] state;
    reg firstPickup, firstPlayer, goingUp;
    reg [25:0] boardingTimer, exitTimer;
    reg playerOnboard, playerBoarding;
    reg [2:0] playerStop;
    reg [1:0] npcStops [0:7];

    assign reserved = state != IDLE || assigned;
    assign pickupPrimary = firstPickup && !firstPlayer;
    assign pickupUp = firstPickup ?
        (firstPlayer ? playerDestination > currentFloor : firstUp[currentFloor]) :
        goingUp;
    assign pickupPlayer = (npcRiders < 4'd3 && !playerOnboard) &&
        ((firstPickup && firstPlayer) ||
         (playerWaiting && playerFloor == currentFloor &&
          (!pickupPrimary || waitingFloors[currentFloor]) &&
          (pickupUp ? playerDestination > currentFloor : playerDestination < currentFloor)));
    wire playerSameFloor = firstPickup && firstPlayer && playerDestination == currentFloor;
    assign pickupSeats = playerSameFloor ? 2'd0 : 2'd3 - npcRiders[1:0] - {1'b0, playerOnboard} -
                         {1'b0, pickupPlayer};
    wire npcWaiting = pickupUp ? waitingUp[currentFloor] : waitingDown[currentFloor];
    assign pickupWanted = state == PICKUP &&
        (pickupPrimary || pickupPlayer || (pickupSeats != 0 && npcWaiting));
    assign playerBoard = state == BOARDING && playerBoarding &&
                         boardingTimer == PICKUP_CYCLES - 26'd1;

    integer floor;
    integer stop;
    reg [1:0] newStops [0:7];
    always @* begin
        for (floor = 0; floor < 8; floor = floor + 1) begin
            newStops[floor] = npcStops[floor];
            for (stop = 0; stop < 3; stop = stop + 1)
                if (stop < boardingCount && boardingDest[3*stop +: 3] == floor)
                    newStops[floor] = newStops[floor] + 2'd1;
        end
    end

    integer index;
    always @(posedge clock) begin
        if (!reset) begin
            state <= IDLE;
            firstPickup <= 0;
            firstPlayer <= 0;
            goingUp <= 0;
            boardingTimer <= 0;
            playerOnboard <= 0;
            playerBoarding <= 0;
            playerStop <= 0;
            npcRiders <= 0;
            npcExitFloor <= 0;
            npcExitCount <= 0;
            exitTimer <= 0;
            carMove <= 0;
            carTarget <= 0;
            for (index = 0; index < 8; index = index + 1)
                npcStops[index] <= 0;
        end else begin
            carMove <= 0;
            if (exitTimer != 0) begin
                exitTimer <= exitTimer - 26'd1;
                if (exitTimer == 26'd1)
                    npcExitCount <= 0;
            end
            case (state)
                IDLE: if (assigned) begin
                    firstPickup <= 1;
                    firstPlayer <= assignedPlayer;
                    carTarget <= assignedFloor;
                    carMove <= 1;
                    state <= APPROACH;
                end
                APPROACH: if (!carMove && !carBusy && currentFloor == carTarget)
                    state <= PICKUP;
                PICKUP: if (pickupGranted) begin
                    goingUp <= pickupUp;
                    firstPickup <= 0;
                    playerBoarding <= pickupPlayer;
                    if (pickupPlayer) begin
                        playerStop <= playerDestination;
                        playerOnboard <= !playerSameFloor;
                    end
                    npcRiders <= npcRiders + {2'b0, boardingCount};
                    for (index = 0; index < 8; index = index + 1)
                        npcStops[index] <= newStops[index];
                    boardingTimer <= 0;
                    state <= (pickupPlayer || boardingCount != 0) ? BOARDING : DEPART;
                end else if (!pickupWanted) begin
                    state <= DEPART;
                end
                BOARDING: if (boardingTimer == PICKUP_CYCLES - 26'd1)
                    state <= DEPART;
                else
                    boardingTimer <= boardingTimer + 26'd1;
                DEPART: if (npcRiders == 0 && !playerOnboard)
                    state <= IDLE;
                else begin
                    // Check each floor in order so later calls can be picked up.
                    carTarget <= goingUp ? currentFloor + 3'd1 : currentFloor - 3'd1;
                    carMove <= 1;
                    state <= TRAVEL;
                end
                TRAVEL: if (!carMove && !carBusy && currentFloor == carTarget) begin
                    npcRiders <= npcRiders - {2'b0, npcStops[currentFloor]};
                    if (npcStops[currentFloor] != 0) begin
                        npcExitFloor <= currentFloor;
                        npcExitCount <= npcStops[currentFloor];
                        exitTimer <= EXIT_CYCLES;
                    end
                    npcStops[currentFloor] <= 0;
                    if (currentFloor == playerStop)
                        playerOnboard <= 0;
                    // The last drop-off still allows a pickup in the same direction.
                    state <= PICKUP;
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule
