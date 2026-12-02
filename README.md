# ECE241 Elevator Game

A two-elevator game written in Verilog for an FPGA. The player selects a floor and solves an arithmetic question to unlock the request. Computer-generated passengers also request rides, so the player shares the elevators with other traffic.

## Presentation

![Slide 1](./presentation-slides/slide-01.png)

![Slide 2](./presentation-slides/slide-02.png)

![Slide 3](./presentation-slides/slide-03.png)

![Slide 4](./presentation-slides/slide-04.png)

![Slide 5](./presentation-slides/slide-05.png)

![Slide 6](./presentation-slides/slide-06.png)

![Slide 7](./presentation-slides/slide-07.png)

![Slide 8](./presentation-slides/slide-08.png)

![Slide 9](./presentation-slides/slide-09.png)

![Slide 10](./presentation-slides/slide-10.png)

![Slide 11](./presentation-slides/slide-11.png)

![Slide 12](./presentation-slides/slide-12.png)

![Slide 13](./presentation-slides/slide-13.png)

![Slide 14](./presentation-slides/slide-14.png)

![Slide 15](./presentation-slides/slide-15.png)

![Slide 16](./presentation-slides/slide-16.png)

![Slide 17](./presentation-slides/slide-17.png)

![Slide 18](./presentation-slides/slide-18.png)

![Slide 19](./presentation-slides/slide-19.png)

![Slide 20](./presentation-slides/slide-20.png)

![Slide 21](./presentation-slides/slide-21.png)

## Game rules

- Floors are numbered 0–7.
- The math challenge uses addition, subtraction, and multiplication with operands from 0 to 9. The player submits a signed answer using Enter.
- A correct answer clears the failure streak and lets the main controller release the player's request. Three consecutive wrong answers end the game until reset.
- The passenger generator creates a pickup and destination every two seconds with a 50 MHz clock. The two floors always differ.

## Verilog modules

| Module | Role |
| --- | --- |
| `main_controller` | Connects the player input, math challenge, and elevator logic. |
| `math` | Generates arithmetic questions, checks answers, and tracks the failure streak. |
| `random` | Uses a 16-bit LFSR to provide decimal digits and raw bits for floor selection. |
| `other_users` | Outputs a pickup floor, destination floor, and one-cycle `requestValid` pulse. |
| `requestController` | Captures a player floor selection and holds it until acknowledged. |
| `elevatorAssignment` | Selects an elevator for an accepted request. |

## Running in Quartus

1. Open the Quartus project and add the Verilog source files.
2. Set the integrated top-level module as the top-level entity and apply the board's pin assignments.
3. Connect the design to the board's 50 MHz clock, compile, and program the FPGA.

## Project status

The math challenge, player request capture, and periodic passenger generator have been drafted. The shared request queue and its integration with elevator movement are in progress. The intended flow is for the queue to hold player and passenger requests until the elevator assignment logic accepts them.
