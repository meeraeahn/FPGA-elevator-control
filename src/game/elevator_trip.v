module elevator_trip #(
    parameter [25:0] PICKUP_CYCLES = 26'd50000000,
    parameter [25:0] EXIT_CYCLES = 26'd50000000
)(
    clock, reset, runEnabled, assigned, assignedFloor,
    currentFloor, carBusy, playerDestination,
    waitingUp, waitingDown, firstUp,
    reserved, pickupWanted, pickupPrimary, pickupUp,
    pickupSeats, pickupGranted, boardingPlayer,
    boardingCount, boardingDest, playerBoard,
    carMove, carTarget, npcRiders, npcExitFloor, npcExitCount
);

//purpose: control elevator trips, picking up and dropping off passengers

//INPUTS
input clock, reset, runEnabled;
input assigned, carBusy;
input [2:0] assignedFloor, currentFloor, playerDestination;
input [7:0] waitingUp, waitingDown, firstUp;
input pickupGranted, boardingPlayer;
input [1:0] boardingCount;
input [8:0] boardingDest;

//OUTPUTS
output reserved, pickupWanted, pickupPrimary;
output reg pickupUp;
output [1:0] pickupSeats;
output playerBoard;
output reg carMove;
output reg [2:0] carTarget;
output reg [3:0] npcRiders;
output reg [2:0] npcExitFloor;
output reg [1:0] npcExitCount;

// ELEVATOR TRIP FSM
localparam [2:0] idle = 3'b000, approach = 3'b001,
                 pickup = 3'b010, boarding = 3'b011,
                 depart = 3'b100, travel = 3'b101;

reg [2:0] state;
reg firstPickup, goingUp;
reg [25:0] boardingTimer, exitTimer;
reg playerOnboard, playerBoarding;
reg [2:0] playerStop;
reg [1:0] npcStops [0:7];

// PICKUP LOGIC

// elevator is reserved if it is assigned or doing a trip
assign reserved = (state != idle || assigned);
assign pickupPrimary = firstPickup;

// determine direction of pickup
always @(*) begin
    if(firstPickup)
        pickupUp = firstUp[currentFloor];
    else
        pickupUp = goingUp;
end

// elevator can hold a maximum of 3 passengers
assign pickupSeats = 2'd3 - npcRiders[1:0]
                     - {1'b0, playerOnboard};

reg ridersWaiting;

// check if passengers are waiting in the same direction
always @(*) begin
    if(pickupUp)
        ridersWaiting = waitingUp[currentFloor];
    else
        ridersWaiting = waitingDown[currentFloor];
end

assign pickupWanted = state == pickup &&
    (pickupPrimary || (pickupSeats != 0 && ridersWaiting));

// player boards when boarding timer is done
assign playerBoard = state == boarding && playerBoarding &&
                     boardingTimer == PICKUP_CYCLES - 26'd1;


// NPC DESTINATION LOGIC

integer floor;
integer stop;
reg [1:0] newStops [0:7];

always @(*) begin

    // go through all 8 floors
    for(floor = 0; floor < 8; floor = floor + 1) begin

        newStops[floor] = npcStops[floor];

        // check destination of each passenger boarding
        for(stop = 0; stop < 3; stop = stop + 1) begin

            if(stop < boardingCount &&
               boardingDest[3*stop +: 3] == floor) begin

                newStops[floor] = newStops[floor] + 2'd1;

            end
        end
    end
end


// TRIP CONTROL LOGIC

integer index;

always @(posedge clock) begin

    // RESET LOGIC
    if(!reset) begin

        state <= idle;
        firstPickup <= 0;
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

        // reset number of passengers getting off at each floor
        for(index = 0; index < 8; index = index + 1)
            npcStops[index] <= 0;

    end else if(runEnabled) begin

        carMove <= 0; // default

        // timer for displaying NPCs exiting elevator
        if(exitTimer != 0) begin

            exitTimer <= exitTimer - 26'd1;

            if(exitTimer == 26'd1)
                npcExitCount <= 0;

        end

        case(state)

        // wait for elevator assignment
        idle: begin

            if(assigned) begin

                firstPickup <= 1;
                carTarget <= assignedFloor;
                carMove <= 1;
                state <= approach;

            end
        end

        // move elevator to pickup floor
        approach: begin

            if(!carMove && !carBusy &&
               currentFloor == carTarget)
                state <= pickup;

        end

        // pick up passengers
        pickup: begin

            if(pickupGranted) begin

                goingUp <= pickupUp;
                firstPickup <= 0;
                playerBoarding <= boardingPlayer;

                // store player's destination
                if(boardingPlayer) begin

                    playerStop <= playerDestination;
                    playerOnboard <=
                        (playerDestination != currentFloor);

                end

                // update number of NPCs in elevator
                npcRiders <= npcRiders +
                             {2'b0, boardingCount};

                for(index = 0; index < 8; index = index + 1)
                    npcStops[index] <= newStops[index];

                boardingTimer <= 0;

                // only go to boarding if someone is boarding
                if(boardingPlayer || boardingCount != 0)
                    state <= boarding;
                else
                    state <= depart;

            end else if(!pickupWanted) begin

                state <= depart;

            end
        end

        // wait for passengers to board
        boarding: begin

            if(boardingTimer == PICKUP_CYCLES - 26'd1)
                state <= depart;
            else
                boardingTimer <= boardingTimer + 26'd1;

        end

        // determine next floor
        depart: begin

            // if no passengers left, elevator becomes idle
            if(npcRiders == 0 && !playerOnboard)
                state <= idle;

            else begin

                // move 1 floor at a time
                // allows elevator to pick up more passengers
                if(goingUp)
                    carTarget <= currentFloor + 3'd1;
                else
                    carTarget <= currentFloor - 3'd1;

                carMove <= 1;
                state <= travel;

            end
        end

        // move elevator and drop off passengers
        travel: begin

            if(!carMove && !carBusy &&
               currentFloor == carTarget) begin

                // subtract NPCs getting off at current floor
                npcRiders <= npcRiders -
                             {2'b0, npcStops[currentFloor]};

                if(npcStops[currentFloor] != 0) begin

                    npcExitFloor <= currentFloor;
                    npcExitCount <= npcStops[currentFloor];
                    exitTimer <= EXIT_CYCLES;

                end

                npcStops[currentFloor] <= 0;

                // check if player reached destination
                if(currentFloor == playerStop)
                    playerOnboard <= 0;

                // check if more passengers need to board
                state <= pickup;

            end
        end

        default: state <= idle;

        endcase
    end
end

endmodule
