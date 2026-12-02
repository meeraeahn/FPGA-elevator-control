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

//purpose: control where the elevator goes and which passengers
//get on and off the elevator

//PARAMETERS
// PICKUP_CYCLES = 1 second delay for passengers to board
// EXIT_CYCLES = 1 second to display NPCs getting off


//INPUTS
// clock = 50 MHz clock
// reset = active low reset
// runEnabled = 1 when game is running
// assigned = elevator has been assigned a request
// carBusy = elevator is currently moving
// assignedFloor = floor where elevator needs to pick someone up
// currentFloor = current floor of elevator
// playerDestination = floor player wants to go to
// waitingUp = floors with passengers waiting to go up
// waitingDown = floors with passengers waiting to go down
// firstUp = direction of first waiting passenger on each floor
// pickupGranted = elevator has permission to pick up passengers
// boardingPlayer = 1 if player is part of the pickup
// boardingCount = number of NPCs getting on
// boardingDest = destination floors of NPCs getting on

input clock, reset, runEnabled;
input assigned, carBusy;
input [2:0] assignedFloor, currentFloor, playerDestination;
input [7:0] waitingUp, waitingDown, firstUp;
input pickupGranted, boardingPlayer;
input [1:0] boardingCount;
input [8:0] boardingDest;


//OUTPUTS
// reserved = elevator is already assigned or doing a trip
// pickupWanted = elevator wants to pick up passengers
// pickupPrimary = 1 if this is the original pickup
// pickupUp = direction of pickup, 1 for up and 0 for down
// pickupSeats = number of seats available in elevator
// playerBoard = signals player controller that player has boarded
// carMove = tells elevator controller to move
// carTarget = next floor elevator needs to move to
// npcRiders = number of NPCs currently inside elevator
// npcExitFloor = floor where NPCs just got off
// npcExitCount = number of NPCs that just got off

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

// idle = waiting for a request
// approach = moving to original pickup floor
// pickup = checking and picking up passengers
// boarding = waiting for passengers to get on
// depart = determining where to go next
// travel = moving to next floor and dropping off passengers

localparam [2:0] idle = 3'b000, approach = 3'b001,
                 pickup = 3'b010, boarding = 3'b011,
                 depart = 3'b100, travel = 3'b101;


// INTERNAL REGISTERS

// state = current state of FSM
// firstPickup = remembers if this is the original pickup
// goingUp = remembers direction elevator is travelling
// boardingTimer = counter for boarding delay
// exitTimer = counter for displaying NPCs getting off
// playerOnboard = remembers if player needs to be transported
// playerBoarding = remembers if player is part of current pickup
// playerStop = stores the player's destination
// npcStops = stores how many NPCs need to get off at each floor

reg [2:0] state;
reg firstPickup, goingUp;
reg [25:0] boardingTimer, exitTimer;
reg playerOnboard, playerBoarding;
reg [2:0] playerStop;

// 8 floors with a maximum of 3 NPCs getting off at each floor
// each floor needs 2 bits to store a number from 0 to 3

reg [1:0] npcStops [0:7];


// PICKUP LOGIC

// elevator is reserved if it is already doing a trip
// or if it just received an assignment
// prevents elevator from being assigned another trip

assign reserved = (state != idle || assigned);

// tell queue if this is the original pickup
assign pickupPrimary = firstPickup;


// DETERMINE DIRECTION OF PICKUP

always @(*) begin

    // if this is the original pickup, use the direction
    // of the first passenger waiting on that floor

    if(firstPickup)
        pickupUp = firstUp[currentFloor];

    // otherwise keep picking up passengers going
    // in the same direction as the elevator

    else
        pickupUp = goingUp;

end


// CALCULATE AVAILABLE SEATS

// elevator can hold a maximum of 3 passengers
// subtract number of NPCs and player from total capacity

assign pickupSeats = 2'd3 - npcRiders[1:0]
                     - {1'b0, playerOnboard};


// CHECK IF PASSENGERS ARE WAITING

// ridersWaiting = 1 if passengers are waiting on current floor
// and want to go in the same direction as elevator

reg ridersWaiting;

always @(*) begin

    if(pickupUp)
        ridersWaiting = waitingUp[currentFloor];

    else
        ridersWaiting = waitingDown[currentFloor];

end


// elevator wants to pick up passengers if it is in pickup state
// and this is either the original pickup
// or there are available seats and passengers waiting

assign pickupWanted = state == pickup &&
    (pickupPrimary || (pickupSeats != 0 && ridersWaiting));


// tell player controller that player has boarded
// once the 1 second boarding timer is done

assign playerBoard = state == boarding && playerBoarding &&
                     boardingTimer == PICKUP_CYCLES - 26'd1;


// NPC DESTINATION LOGIC

// floor = used to go through all 8 floors
// stop = used to go through each NPC getting on
// newStops = updated number of NPCs getting off at each floor

integer floor;
integer stop;
reg [1:0] newStops [0:7];

always @(*) begin

    // go through all floors from 0 to 7

    for(floor = 0; floor < 8; floor = floor + 1) begin

        // start with number of NPCs already getting off
        // at this floor so we dont lose previous destinations

        newStops[floor] = npcStops[floor];

        // go through each possible NPC getting on
        // maximum of 3 NPCs can board

        for(stop = 0; stop < 3; stop = stop + 1) begin

            // stop < boardingCount checks if NPC is actually boarding

            // boardingDest contains 3 destinations in 9 bits
            // stop = 0 checks bits [2:0]
            // stop = 1 checks bits [5:3]
            // stop = 2 checks bits [8:6]

            if(stop < boardingCount &&
               boardingDest[3*stop +: 3] == floor) begin

                // if NPC wants to get off at this floor,
                // increase number of NPCs getting off by 1

                newStops[floor] = newStops[floor] + 2'd1;

            end
        end
    end
end


// TRIP CONTROL LOGIC

// index = used to go through all 8 floors
integer index;

always @(posedge clock) begin

    // RESET LOGIC

    if(!reset) begin

        // reset FSM and all passenger information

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

        // reset number of NPCs getting off at each floor

        for(index = 0; index < 8; index = index + 1)
            npcStops[index] <= 0;

    end else if(runEnabled) begin

        // reset carMove to 0 every clock cycle so it doesnt
        // keep sending movement requests to elevator controller

        carMove <= 0;


        // NPC EXIT TIMER

        // count down from 50 million to 0
        // so NPCs getting off are displayed for 1 second

        if(exitTimer != 0) begin

            exitTimer <= exitTimer - 26'd1;

            // stop displaying NPCs getting off when timer ends

            if(exitTimer == 26'd1)
                npcExitCount <= 0;

        end


        // FSM LOGIC

        case(state)


        // IDLE STATE

        // wait until elevator is assigned a request

        idle: begin

            if(assigned) begin

                // remember that this is the original pickup
                firstPickup <= 1;

                // set target to floor where passenger is waiting
                carTarget <= assignedFloor;

                // tell elevator controller to start moving
                carMove <= 1;

                state <= approach;

            end
        end


        // APPROACH STATE

        // wait until elevator reaches original pickup floor

        approach: begin

            // make sure movement request has been sent,
            // elevator is no longer busy and is at correct floor

            if(!carMove && !carBusy &&
               currentFloor == carTarget)

                state <= pickup;

        end


        // PICKUP STATE

        pickup: begin

            // wait until main controller gives this elevator
            // permission to pick up passengers from queue

            if(pickupGranted) begin

                // save direction elevator will be travelling
                goingUp <= pickupUp;

                // original pickup has now been processed
                firstPickup <= 0;

                // remember if player is getting on
                playerBoarding <= boardingPlayer;


                // PLAYER BOARDING LOGIC

                if(boardingPlayer) begin

                    // save floor where player needs to get off
                    playerStop <= playerDestination;

                    // player only needs to be transported if
                    // destination is different from current floor

                    playerOnboard <=
                        (playerDestination != currentFloor);

                end


                // NPC BOARDING LOGIC

                // add number of NPCs getting on to number
                // of NPCs already inside elevator

                npcRiders <= npcRiders +
                             {2'b0, boardingCount};

                // save updated destinations of all NPCs
                // calculated in combinational logic above

                for(index = 0; index < 8; index = index + 1)
                    npcStops[index] <= newStops[index];

                // reset timer before passengers start boarding

                boardingTimer <= 0;

                // if player or any NPCs are getting on,
                // go to boarding state to wait 1 second

                if(boardingPlayer || boardingCount != 0)
                    state <= boarding;

                // if nobody is getting on, skip boarding

                else
                    state <= depart;

            end else if(!pickupWanted) begin

                // if nobody needs to be picked up,
                // continue to next floor or finish trip

                state <= depart;

            end
        end


        // BOARDING STATE

        // wait 1 second for passengers to get on elevator

        boarding: begin

            if(boardingTimer == PICKUP_CYCLES - 26'd1)
                state <= depart;

            else
                boardingTimer <= boardingTimer + 26'd1;

        end


        // DEPART STATE

        // determine if elevator needs to keep moving

        depart: begin

            // if no NPCs or player are inside,
            // trip is finished and elevator is available again

            if(npcRiders == 0 && !playerOnboard)
                state <= idle;

            else begin

                // move 1 floor at a time instead of directly
                // to destination so elevator can pick up and
                // drop off other passengers along the way

                if(goingUp)
                    carTarget <= currentFloor + 3'd1;

                else
                    carTarget <= currentFloor - 3'd1;

                // tell elevator controller to move to next floor

                carMove <= 1;
                state <= travel;

            end
        end


        // TRAVEL STATE

        // wait until elevator reaches next floor

        travel: begin

            if(!carMove && !carBusy &&
               currentFloor == carTarget) begin

                // subtract number of NPCs getting off at this
                // floor from total number of NPCs inside

                npcRiders <= npcRiders -
                             {2'b0, npcStops[currentFloor]};


                // NPC EXIT LOGIC

                // if NPCs need to get off at current floor

                if(npcStops[currentFloor] != 0) begin

                    // send floor and number of NPCs getting off
                    // to VGA display

                    npcExitFloor <= currentFloor;
                    npcExitCount <= npcStops[currentFloor];

                    // start 1 second timer for displaying
                    // NPCs getting off

                    exitTimer <= EXIT_CYCLES;

                end

                // reset number of NPCs getting off at this floor
                // since they have already gotten off

                npcStops[currentFloor] <= 0;


                // PLAYER EXIT LOGIC

                // if player has reached their destination,
                // player no longer needs to be transported

                if(currentFloor == playerStop)
                    playerOnboard <= 0;

                // return to pickup state to check if more
                // passengers want to get on at current floor

                state <= pickup;

            end
        end


        // return to idle if FSM enters an invalid state

        default: state <= idle;

        endcase
    end
end

endmodule
