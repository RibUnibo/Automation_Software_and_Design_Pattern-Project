# Automation Software and Design Patterns – Conveyor & Cutter Control

![B&R Automation Studio](https://img.shields.io/badge/B%26R-Automation%20Studio%204.12-ff8800)
![IEC 61131-3](https://img.shields.io/badge/IEC%2061131--3-Structured%20Text-1f4e79)
![PLCopen](https://img.shields.io/badge/PLCopen-Motion%20(ACP10)-2e7d32)
![mapp Motion](https://img.shields.io/badge/mapp%20Motion-MpAxisBasic%20%7C%20MpAxisCoupling-6a1b9a)

PLC software for a **two-axis cutting machine**: a **conveyor** (master axis) carries products under a **knife** (slave axis) that cuts each product when a photocell detects it. The same machine is controlled in two ways:

| | **Exercise 1 – Positioning mode** | **Exercise 2 – Electronic cam (flying cut)** |
|---|---|---|
| Conveyor during the cut | **Stops** under the blade | **Never stops** |
| Knife motion | Absolute move (cut) + additive move (return) | Follows the conveyor through an **electronic cam** |
| Motion library | PLCopen `MC_*` blocks, wrapped in a custom FB | B&R mapp Motion: `MpAxisBasic` + `MpAxisCoupling` |
| Throughput | Lower (stop-and-go) | Higher (continuous line) |
| Main difficulty | Stopping exactly under the blade at any speed | Synchronising the knife with the moving product |

Both exercises run on a B&R **X20CP1382** PLC with two **ACOPOS** drives, either in the **Industrial Physics** 3D simulator or on the physical lab I/O board.

<table>
<tr>
<td align="center"><img src="docs/images/ex1_positioning_cut.gif" width="420"><br><b>Exercise 1</b>: the conveyor stops, the knife cuts, the conveyor restarts</td>
<td align="center"><img src="docs/images/ex2_cam_flying_cut.gif" width="420"><br><b>Exercise 2</b>: the knife cuts on the fly while the conveyor keeps moving</td>
</tr>
</table>

> Course project for *Automation Software and Design Patterns M*, University of Bologna.
> Group 1‑A: **Matteo Ribichini**, **Simone Mancine**, **Stefan Mandaru**.

---

## Contents

- [Repository structure](#repository-structure)
- [Requirements](#requirements)
- [How to use the code](#how-to-use-the-code)
- [Operating the machine](#operating-the-machine)
- [Software architecture](#software-architecture)
- [Exercise 1 – Positioning mode](#exercise-1--positioning-mode)
- [Exercise 2 – Electronic cam](#exercise-2--electronic-cam)
- [Safety and error handling](#safety-and-error-handling)
- [Presentation](#presentation)

---

## Repository structure

```
.
├── Exercise1_Positioning/
│   └── Logical/
│       ├── Global.var              # Shared flags between programs (the "bus")
│       ├── MAIN/                   # Top-level machine FSM
│       ├── CONVEYOR/               # Master axis FSM
│       ├── KNIFE/                  # Slave axis FSM
│       ├── SIM_INPUT/              # Buttons/knobs: simulator or real board
│       ├── SIM_OUTPUT/             # LEDs and axis positions to the simulator
│       ├── Libraries/
│       │   ├── AXIS_MOV/           # MyGenericAxis: one FB for any PLCopen axis
│       │   └── ClocksGen/          # BlinkSystem: 100 ms clock for blinking LEDs
│       ├── gAxis01obj/, gAxis02obj/  # ACP10 axis objects (conveyor, knife)
│       └── mappView/               # HMI pages (Industrial Physics + physical board)
│
├── Exercise2_Electronic_Cam/
│   ├── Logical/
│   │   ├── Global.var              # Shared flags between programs
│   │   ├── MAIN/  CONVEYOR/  KNIFE/  SIM_INPUT/  SIM_OUTPUT/
│   │   ├── Cam/Cam.cam             # Electronic cam profile
│   │   └── gConveyorobj/, gKnifeobj/  # ACP10 axis objects
│   └── Physical/Config1/X20CP1382/Motion/   # mapp Motion axis configuration
│
├── Lab_Board_Versions/             # Complete AS projects run on the physical lab setup
│   ├── Exercise1_LabBoard/         # EX1.apj + Logical + Physical (hardware configuration)
│   └── Exercise2_LabBoard/         # Exercise2_V1.apj + Logical + Physical
│
└── docs/
    ├── Presentation.pdf            # Project presentation (state diagrams, design choices)
    └── images/
```

| Folder | What it is | When to use it |
|---|---|---|
| `Exercise1_Positioning/`, `Exercise2_Electronic_Cam/` | **Delivered version**: final code with cleaned-up English comments | Reading and reviewing the code |
| [`Lab_Board_Versions/`](Lab_Board_Versions/) | **Complete projects** (`.apj` + hardware configuration) that ran on the real X20 PLC and drives; same logic, few small differences | Opening a ready-made project in Automation Studio |

The differences between the two versions are listed in [`Lab_Board_Versions/README.md`](Lab_Board_Versions/README.md#differences-from-the-delivered-version).

Each program folder follows the standard Automation Studio layout:

| File | Content |
|---|---|
| `Init.st` | Code executed once at start-up |
| `Cyclic.st` | Code executed every task cycle (the FSM lives here) |
| `Exit.st` | Code executed when the task is removed |
| `Types.typ` | Data types (state enumerations) |
| `Variables.var` | Local variables of the program |
| `IEC.prg` | Program declaration |

---

## Requirements

| Item | Used in this project |
|---|---|
| IDE | **B&R Automation Studio 4.12** (project files saved with 4.12.6) |
| PLC | **X20CP1382**, Automation Runtime **C4.83** |
| Drives | 2 × ACOPOS axes, ACP10 motion |
| Motion libraries | Ex. 1: PLCopen `MC_*` (ACP10_MC) · Ex. 2: mapp Motion (`MpAxisBasic`, `MpAxisCoupling`) |
| Other libraries | `AsIODiag` (simulation detection, Ex. 1) |
| HMI | mapp View (Ex. 1) |
| Simulation | **B&R Industrial Physics** + ArSim |

---

## How to use the code

There are two ways to get a running project:

| | Option A – open a lab-board project | Option B – import the delivered code |
|---|---|---|
| Start from | `Lab_Board_Versions/ExerciseN_LabBoard/*.apj` | `ExerciseN_.../Logical` |
| Hardware configuration | Included (`Physical/`) | To be created |
| Code | Lab-board version | Delivered version |
| Still needed | B&R libraries + Industrial Physics ComTCP package (see [`Lab_Board_Versions/README.md`](Lab_Board_Versions/README.md#how-to-open-them)) | Everything in the steps below |

The B&R system libraries and the Industrial Physics communication package (`ComTCP`) are not part of this repository: the first are proprietary B&R binaries, the second was provided by the course.

**Option B – import the delivered code into a new project:**

```mermaid
flowchart TD
    A["1. Create a project in Automation Studio 4.12<br/>CPU X20CP1382 + 2 ACOPOS axes"] --> B["2. Copy the content of ExerciseN/Logical<br/>into the project's Logical view"]
    B --> C["3. Add the libraries<br/>Ex.1: ACP10_MC, AsIODiag · Ex.2: mapp Motion"]
    C --> D["4. Link the axes<br/>Ex.1: gAxis01 / gAxis02 · Ex.2: gAxisConveyor / gAxisKnife"]
    D --> E{Where does it run?}
    E -- Simulation --> F["5a. Add the Industrial Physics TCP package<br/>(provides ComTCP_SimInputs / ComTCP_SimOutputs)<br/>Run on ArSim and start the 3D scene"]
    E -- Lab board --> G["5b. Map DI1–DI6, DO3–DO6, P1, P2 and the<br/>7-segment display in the I/O mapping"]
    F --> H["6. Assign the programs to cyclic tasks,<br/>build, transfer, run"]
    G --> H
```

**Simulation or real board**

| | Exercise 1 | Exercise 2 |
|---|---|---|
| How the mode is selected | Automatic: `DiagCpuIsSimulated()` in `SIM_INPUT` | Manual: global variable `SIMULATION` (default `FALSE` = lab board) |
| Simulator I/O | Active (`ComTCP_SimInputs` / `ComTCP_SimOutputs`) | The simulator button/LED lines in `SIM_INPUT` and `SIM_OUTPUT` are commented out: uncomment them to use Industrial Physics |
| Speed setpoints in simulation | Set from the mapp View HMI page | Knob 0 of the simulator |

---

## Operating the machine

### I/O map

| Input / output | Exercise 1 | Exercise 2 |
|---|---|---|
| DI1 | Power (maintained switch) | Machine INIT (power + homing) |
| DI2 | Emergency stop | Emergency stop |
| DI3 | Start / pause / resume | Start |
| DI4 | – (LED only) | Pause |
| DI5 | Product trigger (photocell) | Product trigger (photocell) |
| DI6 | Error reset | Error reset |
| P1 | Conveyor speed | Conveyor speed |
| P2 | Knife speed | – |
| 7-segment display | Actual conveyor speed | Actual conveyor speed |

| LED | Off | Blinking | On |
|---|---|---|---|
| DI3 (green) | Not ready | Ready to start | Running |
| DI4 (red) | Not running | – | Running |
| DI5 | – | Knife busy cutting | – |
| DI6 (red) | No error | Error | – |

In simulation (Exercise 1) the buttons of the Industrial Physics panel are mapped as follows: yellow = power, start = start/pause, mushroom = emergency, white = product trigger, stop = error reset.

### Exercise 1 – start-up sequence

```mermaid
flowchart LR
    P["Power ON<br/>(DI1)"] --> H["Automatic homing<br/>of both axes"]
    H --> S1["Press START<br/>(DI3)"]
    S1 --> V["Set speeds<br/>conveyor (P1), knife (P2)"]
    V --> S2["Press START again<br/>max speed locked"]
    S2 --> R["Homing, then the<br/>conveyor runs"]
    R --> T["Product trigger (DI5)<br/>→ stop, cut, restart"]
    T --> T
```

- **START while running** pauses the conveyor (feed-hold); START again resumes. If pressed during a cut, the pause is applied only after the cut ends.
- **Trigger pressed while the conveyor is braking or accelerating** → machine error (DI6 blinks). The error reset (DI6) clears it and re-homes both axes; switching the power off also resets the machine.
- **Emergency (DI2)** stops everything; after releasing it, the error reset (DI6) re-homes both axes and returns to the start.

### Exercise 2 – start-up sequence

```mermaid
flowchart LR
    I["INIT ON<br/>(DI1)"] --> C["Power + homing<br/>+ cam coupling"]
    C --> G["Green LED blinks<br/>(ready)"]
    G --> S["Press START<br/>(DI3)"]
    S --> R["Conveyor runs<br/>continuously"]
    R --> T["Product trigger (DI5)<br/>→ flying cut"]
    T --> T
```

- **PAUSE (DI4)** stops the line in phase; START resumes it. During a cut the pause waits until the stroke is complete.
- **INIT OFF** performs a controlled shutdown of both axes.

---

## Software architecture

Both exercises use the same pattern: **one finite-state machine (FSM) per concern**, each running in its own cyclic task.

- `MAIN` decides **what** the machine should do (machine policy).
- `CONVEYOR` and `KNIFE` decide **how** to move their axis (axis mechanics).
- `SIM_INPUT` and `SIM_OUTPUT` isolate the I/O, so the same logic runs on the simulator and on the real board.

The programs **never call each other**. They exchange boolean request and status flags through `Global.var`, which acts as a shared bus:

```mermaid
flowchart LR
    IN["SIM_INPUT<br/>buttons, knobs,<br/>speed limits"] -->|"BTN_*, speeds"| G[("Global.var<br/>shared flags")]
    G <-->|"requests ↓ / status ↑"| M["MAIN<br/>machine FSM"]
    G <-->|"enable, stop request ↓<br/>stopped, ready ↑"| C["CONVEYOR<br/>master axis FSM"]
    G <-->|"enable, cam request ↓<br/>done ↑"| K["KNIFE<br/>slave axis FSM"]
    G -->|"LEDs, positions"| OUT["SIM_OUTPUT<br/>LEDs, 3D scene,<br/>display"]
```

Design rules applied in both projects:

| Rule | Why |
|---|---|
| Request/status handshake through flags | Modules stay independent and can be tested one at a time |
| Emergency and shutdown checked **before** the `CASE` of each FSM | Safety pre-empts any state; it is not hidden inside a branch |
| Transitions wait on function-block feedback (`Done`, `PowerOn`, `IsHomed`, `UpdateDone`, …), not on timers | Robust to timing variations |
| Rising edges computed once per cycle | A button press is consumed exactly once |
| Same Enable → Power → Home → Ready sequence for both axes | The two axis FSMs mirror each other and are easy to compare |

---

## Exercise 1 – Positioning mode

### Cut cycle

```mermaid
sequenceDiagram
    participant PC as Photocell (DI5)
    participant M as MAIN
    participant C as CONVEYOR
    participant K as KNIFE
    Note over C: MC_MoveVelocity (running)
    PC->>M: product detected
    M->>C: ConveyorStopReq
    Note over C: MC_MoveAbsolute to actual + CutDistance<br/>Dec = v² / (2·d)
    C-->>M: ConveyorStopped
    M->>K: KnifeEnable
    Note over K: MC_MoveAbsolute (cut)<br/>MC_MoveAdditive −stroke (return home)
    K-->>M: KnifeDone
    M->>C: ConveyorEnable (resume)
    Note over C: accelerate back to running speed
```

### MAIN state machine

```mermaid
stateDiagram-v2
    [*] --> POWERON_HOME: power on
    POWERON_HOME --> WAIT_START: axes homed
    WAIT_START --> CHECK_SYSTEM: START
    CHECK_SYSTEM --> INIT: START and speeds valid
    INIT --> WAIT_PRODUCT: both axes homed
    WAIT_PRODUCT --> CONVEYOR_STOPPING: product trigger
    CONVEYOR_STOPPING --> CUTTING: conveyor stopped
    CUTTING --> RESUME: knife done
    RESUME --> WAIT_PRODUCT: conveyor at speed
    CONVEYOR_STOPPING --> MACHINE_ERROR: trigger while braking
    RESUME --> MACHINE_ERROR: trigger while accelerating
    WAIT_PRODUCT --> STOPPED: emergency
    CUTTING --> STOPPED: emergency
    STOPPED --> AUTO_INIT: emergency released + error reset
    MACHINE_ERROR --> AUTO_INIT: error reset
    AUTO_INIT --> RESET_HOMING
    RESET_HOMING --> WAIT_START: axes back home
```

The emergency stop leads to `STOPPED` from any running state (`INIT`, `WAIT_PRODUCT`, `CONVEYOR_STOPPING`, `CUTTING`, `RESUME`); only two of these arrows are drawn to keep the diagram readable. Switching the power off returns to `WAIT_START` from any state.

### Axis modules

| Module | States | Motion used |
|---|---|---|
| **CONVEYOR** | `CV_IDLE → CV_HOMING → CV_READY → CV_PRE_RUN → CV_RUNNING → CV_POSITIONING → CV_STOPPED → CV_WAIT_RESUME → CV_ACCELERATING → CV_RUNNING` (+ `CV_PAUSED`, `CV_RESET_HOME`, `CV_RESET_WAIT`) | `MC_MoveVelocity` to run, `MC_MoveAbsolute` to stop under the blade |
| **KNIFE** | `KN_IDLE → KN_HOMING → KN_READY → KN_FWD → KN_WAIT_STOP → KN_BWD → KN_DONE → KN_READY` (+ `KN_PAUSED`, `KN_RESET_HOME`, `KN_RESET_WAIT`) | `MC_MoveAbsolute` to cut, negative `MC_MoveAdditive` to return |

### Key computations

| Quantity | Formula | Purpose |
|---|---|---|
| Distance → motor degrees | `deg = d · 360 · GearRatio / (π · PulleyDiameter)` | Convert the photocell-to-blade distance and the knife stroke |
| Stop target | `CutTargetPosDeg = ActualPos + TargetPosDeg` (absolute) | The stop point is fixed and never overshoots |
| Braking deceleration | `Dec = v² / (2 · d)` × 1.2 safety factor | Stop exactly under the blade at any speed |
| Knife return | `MC_MoveAdditive(−KnifePosDeg)` | On a rotary axis this always takes the short way home |

### Custom libraries

| Library | Block | What it does |
|---|---|---|
| `AXIS_MOV` | `MyGenericAxis` | One reusable FB drives **both** axes. It hides the PLCopen state machine behind a single command input (`CMD_VELOCITY`, `CMD_POSITION`, `CMD_ADD_MOVE`, `CMD_STOP`, `CMD_POWEROFF`, `CMD_RESET`) and wraps `MC_Power`, `MC_Home`, `MC_MoveVelocity`, `MC_MoveAbsolute`, `MC_MoveAdditive`, `MC_Stop`, `MC_Reset` and the read blocks |
| `ClocksGen` | `BlinkSystem` | 100 ms clock used to blink the status LEDs |

```mermaid
stateDiagram-v2
    direction LR
    [*] --> STEP_CHECK_CMD
    STEP_CHECK_CMD --> STEP_WAIT_POWER: enable
    STEP_WAIT_POWER --> STEP_HOMING: MC_Power ok
    STEP_HOMING --> STEP_IDLE: homed
    STEP_IDLE --> STEP_RUN_VELOCITY: CMD_VELOCITY
    STEP_IDLE --> STEP_RUN_POSITION: CMD_POSITION
    STEP_IDLE --> STEP_RUN_ADDITIVE: CMD_ADD_MOVE
    STEP_IDLE --> STEP_STOPPING: CMD_STOP
    STEP_RUN_POSITION --> STEP_IDLE: done
    STEP_RUN_ADDITIVE --> STEP_IDLE: done
    STEP_STOPPING --> STEP_IDLE: done
    STEP_IDLE --> STEP_POWEROFF: CMD_POWEROFF (any time)
    STEP_POWEROFF --> STEP_CHECK_CMD
```

### Runtime parameters

| Parameter | Variable | Default / range |
|---|---|---|
| Conveyor speed | `RequestedConveyorVel` (P1 / HMI) | 0 … `MaxConveyorVel` |
| Conveyor speed ceiling | `MaxConveyorVel` | Locked at START, ≤ 573.24 deg/s |
| Photocell → blade distance | `CutDistance` | 8 |
| Knife speed | `RequestedKnifeVel` (P2 / HMI) | 0 … 300 deg/s |
| Knife stroke | `KnifeDistance` | 10 |
| Knife acceleration / deceleration | `KnifeAcc`, `KnifeDec` | 500 deg/s² |
| Over-speed policy | `VelProtectionMode` | `TRUE` = clamp, `FALSE` = raise an error |

On the real board the potentiometers are filtered (exponential moving average + 0.5 deadband) so the speed does not jitter.

### HMI (mapp View)

<table>
<tr>
<td><img src="docs/images/hmi_industrial_physics.png" width="420"><br><em>Simulation page: commands, speed gauges, LEDs, current FSM state</em></td>
<td><img src="docs/images/hmi_physical_system.png" width="420"><br><em>Physical-board page: digital inputs, potentiometers, outputs, 7-segment value</em></td>
</tr>
</table>

---

## Exercise 2 – Electronic cam

### Flying-cut cycle

```mermaid
sequenceDiagram
    participant PC as Photocell (DI5)
    participant M as MAIN
    participant C as CONVEYOR (master)
    participant K as KNIFE (slave)
    Note over C: MpAxisBasic.MoveVelocity (never stops)
    PC->>M: product detected
    M->>M: check ALLOW_CUTTING (speed between 0 and 100)
    M->>K: CAM_IN
    K->>K: MasterStartPosition = conveyor position + OFFSET
    K->>K: MpAxisCoupling.Cam := TRUE
    Note over K: knife follows the cam profile
    K->>K: Cam := FALSE as soon as the blade moves (one cut only)
    K-->>M: clears CAM_IN when CommandBusy = FALSE
    M->>M: back to WAIT_PRODUCT
```

### Cam profile

<p align="center"><img src="docs/images/cam_profile.png" width="700"></p>

The cam table (`Logical/Cam/Cam.cam`) maps each conveyor position to a knife position. The knife stays still for most of the master cycle and performs the stroke between 0.7 and 0.9: it reaches full extension at 0.8 and returns. Fix points: (0, 0), (0.7, 0), (0.8, 1), (0.9, 0), (1, 0), joined by 5th-order polynomials so that the knife starts and stops smoothly. The plot is an approximate rendering of that profile.

| Design choice | Effect |
|---|---|
| **One-shot engagement**: the cam is released as soon as the blade starts moving | Exactly one cut per trigger; a second trigger during the stroke cannot stack cuts |
| **`MasterStartPosition = conveyor position + OFFSET`** (OFFSET = 100°) | The cut is anchored to the product that is moving now, with room for the knife to ramp in |
| **Ready handshake**: the knife waits for `MasterReady` and `SlaveReady` | A cut can never start on an unsynchronised pair |
| **`ALLOW_CUTTING` gate** | No cut is possible at an unsafe line speed |
| **Live update of the cut end position** (`RATIO_NUMERATOR`) through `.Update` / `.UpdateDone` | The cam can be rescaled without interrupting a cut |
| **Decoupling before homing**: `.Cam := FALSE` before any absolute move | Avoids moving a slave that is still coupled to the master |

### MAIN state machine

```mermaid
stateDiagram-v2
    [*] --> SYS_WAIT_START
    SYS_WAIT_START --> SYS_WAIT_COUPLING: INIT on (power both axes)
    SYS_WAIT_COUPLING --> SYS_IDLE: axes homed, COUPLING := TRUE
    SYS_IDLE --> SYS_INITIALIZE: START with valid speed
    SYS_INITIALIZE --> SYS_WAIT_PRODUCT
    SYS_WAIT_PRODUCT --> SYS_WAIT_FOR_CUTTING: trigger and ALLOW_CUTTING
    SYS_WAIT_FOR_CUTTING --> SYS_WAIT_PRODUCT: knife clears CAM_IN
    SYS_WAIT_PRODUCT --> SYS_PAUSE: PAUSE
    SYS_PAUSE --> SYS_IDLE: START
    SYS_WAIT_PRODUCT --> SYS_STOP_PHASE: emergency
    SYS_STOP_PHASE --> SYS_HOMING_RECOVERY: RESET
    SYS_HOMING_RECOVERY --> SYS_IDLE: both axes at home
    SYS_WAIT_PRODUCT --> SYS_ERROR_VELOCITY: speed > 100 or axis fault
    SYS_ERROR_VELOCITY --> SYS_ERROR_RECOVERY: RESET with valid speed
    SYS_ERROR_RECOVERY --> SYS_IDLE
    SYS_IDLE --> SYS_SHUTDOWN_PHASE: INIT off (from any state)
    SYS_SHUTDOWN_PHASE --> SYS_WAIT_START: both axes off
```

The emergency stop and the velocity error are checked in every state; for readability they are drawn only from `SYS_WAIT_PRODUCT`. A pause requested during `SYS_WAIT_FOR_CUTTING` is stored in `STOP_REQ` and applied after the cut.

### Axis modules

| Module | Main path | Other states |
|---|---|---|
| **CONVEYOR** | `CONV_WAIT_START → CONV_NOT_POWERED → CONV_WAIT_POWER → CONV_POWERED → CONV_READY → CONV_RUN ⇄ CONV_UPDATE_VELOCITY` | `CONV_STOPPED`, `CONV_RESTORE_PAUSE`, `CONV_ERROR_VELOCITY`, `CONV_HOMING_RECOVERY`, `CONV_SHUTDOWN_PHASE` |
| **KNIFE** | `KN_WAIT_START → KN_NOT_POWERED → KN_WAIT_POWER → KN_POWERED → KN_WAIT_COUPLING → KN_COUPLING_NOT_ACTIVE → KN_COUPLING_READY → KN_READY → KN_CUTTING_PHASE → KN_CUTTING_DONE → KN_READY` | `KN_UPDATE_POSITION`, `KN_STOPPED`, `KN_ERROR_VELOCITY`, `KN_HOMING_RECOVERY`, `KN_SHUTDOWN_PHASE` |

Speed changes on the knob go through `CONV_UPDATE_VELOCITY` (`.Update` → `.UpdateDone`) and are applied without stopping the line.

---

## Safety and error handling

| Event | Exercise 1 | Exercise 2 |
|---|---|---|
| **Emergency stop** | `CMD_STOP` with `EmergencyDec` = 40,000 deg/s² on both axes; highest priority | Checked at the top of every cyclic in CONVEYOR and KNIFE: the conveyor drops `MoveVelocity`, the knife releases the cam |
| **Pause** | Feed-hold; during a cut it is applied only after the cut | Stop in phase; during a cut it is deferred with `STOP_REQ` |
| **Invalid trigger** | Trigger while braking or accelerating → `MACHINE_ERROR` (DI6 blinks) | Trigger ignored unless coupled and `ALLOW_CUTTING` |
| **Speed out of range** | Clamped to the limits every cycle (or error, if configured) | Speed > 100 or axis fault → `ERROR_VELOCITY` (DI6 blinks) |
| **Recovery** | Error reset → automatic re-homing of both axes | `RESET` → both axes return to position 0 (`STATUS_*_AtHome`), then idle |
| **Power off** | Full reset of flags and speeds | Controlled shutdown: power and enable removed from both axes |

---

## Presentation

[`docs/Presentation.pdf`](docs/Presentation.pdf) contains the full project presentation: assignment, state diagrams and descriptions of every FSM, the motion function blocks used and the design choices for both exercises.

---

**Authors (Group 1‑A):** Matteo Ribichini · Simone Mancine · Stefan Mandaru  
**Course:** *Automation Software and Design Patterns M*, University of Bologna
