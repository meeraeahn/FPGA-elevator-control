module main_controller(CLOCK_50, KEY, PS2_CLK, PS2_DAT,
                       VGA_R, VGA_G, VGA_B, VGA_CLK,
                       VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N);

//purpose: to connect all modules together

//INPUTS
// CLOCK_50 = drives all our clocks
// KEY[0] = active low reset
// PS2_CLK = keyboard clock
// PS2_DAT = keyboard data

input CLOCK_50;
inout PS2_CLK, PS2_DAT;
input [3:0] KEY;

//OUTPUTS
output [7:0] VGA_R, VGA_G, VGA_B;
output VGA_CLK, VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N;


// KEYBOARD CONNECTION WIRES

wire [7:0] receiveddata;
wire [0:0] receiveddataen, started, floorvalid, submit;
wire [0:0] correct, wrong, arrived, caught;
wire [0:0] move, check, newgame, newquestion, pickmoney;

wire roundEnding;

wire [2:0] gamestate, floorinput, playerfloor;
wire [2:0] guardfloor, moneyfloor, targetfloor;
wire [1:0] failcount, operator;
wire [3:0] A, B;
wire signed [7:0] finalanswer;


// CONNECT PS2 CONTROLLER MODULE

PS2_Controller ps2(
    .CLOCK_50(CLOCK_50),
    .reset(~KEY[0]),
    .PS2_CLK(PS2_CLK),
    .PS2_DAT(PS2_DAT),
    .received_data(receiveddata),
    .received_data_en(receiveddataen),
    .the_command(8'b00000000),
    .send_command(1'b0)
);

// not using thecommand and sendcommand so set them to 0


// CONNECT KEYBOARD CONTROLLER MODULE

keyboardcontroller keyboard(
    .receiveddata(receiveddata),
    .receiveddataen(receiveddataen),
    .clk(CLOCK_50),
    .reset(KEY[0]),
    .gamestate(gamestate),
    .started(started),
    .floorinput(floorinput),
    .floorvalid(floorvalid),
    .submit(submit),
    .finalanswer(finalanswer)
);


// CONNECT GAME CONTROLLER MODULE

gamecontroller game(
    .clk(CLOCK_50),
    .reset(KEY[0]),
    .started(started),
    .floorinput(floorinput),
    .floorvalid(floorvalid),
    .correct(correct),
    .wrong(wrong),
    .arrived(arrived),
    .submit(submit),
    .caught(caught),
    .failcount(failcount),
    .playerfloor(playerfloor),
    .guardfloor(guardfloor),
    .moneyfloor(moneyfloor),
    .gamestate(gamestate),
    .targetfloor(targetfloor),
    .check(check),
    .newgame(newgame),
    .newquestion(newquestion),
    .pickmoney(pickmoney),
    .move(move),
    .roundEnding(roundEnding)
);


// CONNECT MATH MODULE

math math1(
    .clock(CLOCK_50),
    .start(newquestion),
    .reset(KEY[0]),
    .playerans(finalanswer),
    .enter(check),
    .A(A),
    .B(B),
    .operator(operator),
    .correct(correct),
    .failed(),
    .wrong(wrong),
    .failcount(failcount)
);


// ELEVATOR CONNECTION WIRES

wire [2:0] currentfloor1, currentfloor2;
wire [2:0] targetfloor1, targetfloor2;
wire [2:0] assignedFloor1, assignedFloor2;

wire busy1, busy2;
wire reserved1, reserved2;
wire move1, move2;
wire assign1, assign2;

wire playerboard1, playerboard2;
wire playerstopped, guardstopped;
wire riding1, riding2;

wire [3:0] npcRiders1, npcRiders2;
wire [2:0] npcExitFloor1, npcExitFloor2;
wire [1:0] npcExitCount1, npcExitCount2;

wire requestAccepted;


// GAME ACTIVE LOGIC

wire roundActive;

// game is active during select, math and moving states
assign roundActive = !roundEnding &&
    (gamestate == 3'd1 ||
     gamestate == 3'd2 ||
     gamestate == 3'd3);


// PLAYER AND NPC REQUEST LOGIC

reg playerPending;

wire [2:0] pickupFloor;
wire queuedRequest;
wire wanted1, wanted2;
wire primary1, primary2;
wire up1, up2;
wire [1:0] seats1, seats2;

wire grant1, grant2;
wire requestValid;
wire enqueuePlayer, queueReady;

// elevator 1 gets priority when both want to pick up
assign grant1 = roundActive && wanted1 && !requestAccepted;

assign grant2 = roundActive && wanted2 &&
                !wanted1 && !requestAccepted;

// only assign new request when neither elevator is picking up
assign requestValid = roundActive && !wanted1 &&
                      !wanted2 && queuedRequest;


// store player request until added to queue

always @(posedge CLOCK_50) begin

    if(!KEY[0] || !roundActive)
        playerPending <= 1'b0;

    // player answered math question correctly
    else if(move)
        playerPending <= 1'b1;

    // player request has been added to queue
    else if(enqueuePlayer && queueReady)
        playerPending <= 1'b0;

end


// CONNECT ELEVATOR ASSIGNMENT MODULE

elevatorAssignment assignment1(
    .clock(CLOCK_50),
    .reset(KEY[0]),
    .personfloor(pickupFloor),
    .requestValid(requestValid),
    .floorA(currentfloor1),
    .floorB(currentfloor2),
    .busyA(reserved1),
    .busyB(reserved2),
    .targetA(assignedFloor1),
    .targetB(assignedFloor2),
    .assignA(assign1),
    .assignB(assign2),
    .requestAccepted(requestAccepted)
);


// NPC CONNECTION WIRES

wire [2:0] npcCurrent, npcDest;
wire npcSpawn;
wire enqueueNpc;

assign enqueueNpc = npcSpawn && roundActive;

// if both request at same time, add NPC first
// player request stays pending
assign enqueuePlayer = roundActive &&
                       playerPending && !enqueueNpc;

wire boardingPlayer;
wire [1:0] boardingCount;
wire [8:0] boardingDest;
wire [31:0] waitingCounts;
wire [7:0] waitingUp, waitingDown, firstUp;


// CONNECT OTHER USERS MODULE

other_users npcs(
    .clock(CLOCK_50),
    .reset(KEY[0] && roundActive),
    .current(npcCurrent),
    .dest(npcDest),
    .requestValid(npcSpawn)
);


// PASSENGER PICKUP LOGIC

reg [2:0] enqueueFloor, enqueueDestination;
reg [2:0] boardingFloor;
reg boardingPrimary, boardingUp;
reg [1:0] boardingSeats;

always @(*) begin

    // determine which request to add to queue
    if(enqueuePlayer) begin

        enqueueFloor = playerfloor;
        enqueueDestination = targetfloor;

    end else begin

        enqueueFloor = npcCurrent;
        enqueueDestination = npcDest;

    end

    // determine which elevator is picking up passengers
    if(grant1) begin

        boardingFloor = currentfloor1;
        boardingPrimary = primary1;
        boardingUp = up1;
        boardingSeats = seats1;

    end else begin

        boardingFloor = currentfloor2;
        boardingPrimary = primary2;
        boardingUp = up2;
        boardingSeats = seats2;

    end
end


// CONNECT QUEUE MODULE

// only one elevator can pick up from queue at a time

queue passengerQueue(
    .clock(CLOCK_50),
    .reset(KEY[0]),
    .newcurr(enqueueFloor),
    .dest(enqueueDestination),
    .newreqvalid(enqueuePlayer || enqueueNpc),
    .newreqPlayer(enqueuePlayer),
    .newreqready(queueReady),
    .reqaccepted(roundActive && requestAccepted),
    .outcurr(pickupFloor),
    .outreqvalid(queuedRequest),
    .pickupvalid(grant1 || grant2),
    .pickupfloor(boardingFloor),
    .pickupPrimary(boardingPrimary),
    .pickupUp(boardingUp),
    .pickupSeats(boardingSeats),
    .boardingCount(boardingCount),
    .boardingDest(boardingDest),
    .boardingPlayer(boardingPlayer),
    .waitingUp(waitingUp),
    .waitingDown(waitingDown),
    .firstUp(firstUp),
    .waitingCounts(waitingCounts)
);


// CONNECT ELEVATOR 1 TRIP MODULE

elevator_trip trip1(
    .clock(CLOCK_50),
    .reset(KEY[0]),
    .runEnabled(roundActive),
    .assigned(assign1),
    .assignedFloor(assignedFloor1),
    .currentFloor(currentfloor1),
    .carBusy(busy1),
    .playerDestination(targetfloor),
    .waitingUp(waitingUp),
    .waitingDown(waitingDown),
    .firstUp(firstUp),
    .reserved(reserved1),
    .pickupWanted(wanted1),
    .pickupPrimary(primary1),
    .pickupUp(up1),
    .pickupSeats(seats1),
    .pickupGranted(grant1),
    .boardingPlayer(boardingPlayer),
    .boardingCount(boardingCount),
    .boardingDest(boardingDest),
    .playerBoard(playerboard1),
    .carMove(move1),
    .carTarget(targetfloor1),
    .npcRiders(npcRiders1),
    .npcExitFloor(npcExitFloor1),
    .npcExitCount(npcExitCount1)
);


// CONNECT ELEVATOR 2 TRIP MODULE

elevator_trip trip2(
    .clock(CLOCK_50),
    .reset(KEY[0]),
    .runEnabled(roundActive),
    .assigned(assign2),
    .assignedFloor(assignedFloor2),
    .currentFloor(currentfloor2),
    .carBusy(busy2),
    .playerDestination(targetfloor),
    .waitingUp(waitingUp),
    .waitingDown(waitingDown),
    .firstUp(firstUp),
    .reserved(reserved2),
    .pickupWanted(wanted2),
    .pickupPrimary(primary2),
    .pickupUp(up2),
    .pickupSeats(seats2),
    .pickupGranted(grant2),
    .boardingPlayer(boardingPlayer),
    .boardingCount(boardingCount),
    .boardingDest(boardingDest),
    .playerBoard(playerboard2),
    .carMove(move2),
    .carTarget(targetfloor2),
    .npcRiders(npcRiders2),
    .npcExitFloor(npcExitFloor2),
    .npcExitCount(npcExitCount2)
);


// CONNECT ELEVATOR CONTROLLERS

elevatorcontroller e1(
    .clk(CLOCK_50),
    .reset(KEY[0]),
    .runEnabled(roundActive),
    .move(move1),
    .targetfloor(targetfloor1),
    .currentfloor(currentfloor1),
    .busy(busy1)
);

elevatorcontroller e2(
    .clk(CLOCK_50),
    .reset(KEY[0]),
    .runEnabled(roundActive),
    .move(move2),
    .targetfloor(targetfloor2),
    .currentfloor(currentfloor2),
    .busy(busy2)
);


// CONNECT PLAYER CONTROLLER

playercontroller player(
    .clk(CLOCK_50),
    .reset(KEY[0]),
    .runEnabled(roundActive),
    .playerboard1(playerboard1),
    .playerboard2(playerboard2),
    .currentfloor1(currentfloor1),
    .currentfloor2(currentfloor2),
    .targetfloor(targetfloor),
    .playerfloor(playerfloor),
    .playerstopped(playerstopped),
    .arrived(arrived),
    .riding1(riding1),
    .riding2(riding2)
);


// CONNECT GUARD CONTROLLER

guardcontroller guard(
    .clk(CLOCK_50),
    .reset(KEY[0]),
    .guardstart(roundActive),
    .playerfloor(playerfloor),
    .guardfloor(guardfloor),
    .guardstopped(guardstopped)
);


// CONNECT COLLISION MODULE

collision collisionCheck(
    .playerfloor(playerfloor),
    .guardfloor(guardfloor),
    .playerstopped(playerstopped),
    .guardstopped(guardstopped),
    .caught(caught)
);


// RANDOM MONEY FLOOR LOGIC

wire [5:0] moneyRandomBits;
reg [2:0] savedMoneyFloor;

random moneyRandom(
    .clock(CLOCK_50),
    .reset(KEY[0]),
    .lfsr_bits(moneyRandomBits)
);

// store randomly generated floor when pickmoney = 1
always @(posedge CLOCK_50) begin

    if(!KEY[0])
        savedMoneyFloor <= 3'd0;

    else if(pickmoney)
        savedMoneyFloor <= moneyRandomBits[2:0];

end

assign moneyfloor = savedMoneyFloor;


// VGA OUTPUT LOGIC

// convert 3 bit colours to 8 bit VGA outputs
wire [2:0] red9, green9, blue9;

assign VGA_R = {red9, red9, red9[2:1]};
assign VGA_G = {green9, green9, green9[2:1]};
assign VGA_B = {blue9, blue9, blue9[2:1]};


// CONNECT VGA DISPLAY MODULE

vga_display display(
    .clock(CLOCK_50),
    .reset(KEY[0]),
    .gamestate(gamestate),
    .playerfloor(playerfloor),
    .guardfloor(guardfloor),
    .moneyfloor(moneyfloor),
    .targetfloor(targetfloor),
    .currentfloor1(currentfloor1),
    .currentfloor2(currentfloor2),
    .busy1(reserved1),
    .busy2(reserved2),
    .A(A),
    .B(B),
    .operator(operator),
    .riding1(riding1),
    .riding2(riding2),
    .npcRiders1(npcRiders1),
    .npcRiders2(npcRiders2),
    .npcExitFloor1(npcExitFloor1),
    .npcExitFloor2(npcExitFloor2),
    .npcExitCount1(npcExitCount1),
    .npcExitCount2(npcExitCount2),
    .waitingCounts(waitingCounts),
    .VGA_R(red9),
    .VGA_G(green9),
    .VGA_B(blue9),
    .VGA_CLK(VGA_CLK),
    .VGA_HS(VGA_HS),
    .VGA_VS(VGA_VS),
    .VGA_BLANK_N(VGA_BLANK_N),
    .VGA_SYNC_N(VGA_SYNC_N)
);

endmodule
