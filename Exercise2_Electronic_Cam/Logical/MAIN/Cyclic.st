
PROGRAM _CYCLIC
	
////// PLC POWER SWITCHED ON ////////

	IF NOT BTN_INIT THEN
		State := SYS_SHUTDOWN_PHASE;
	END_IF;

/////////////////////////////////////
	
	CASE (State) OF
		// Initial state. Waits for the operator to initialize the machine.
		SYS_WAIT_START:
			
			IF BTN_INIT THEN
				CONVEYOR_POWER := TRUE;
				KNIFE_POWER := TRUE;
				State := SYS_WAIT_COUPLING;
			END_IF;
			
			IF (BTN_STOP_MACHINE OR ERROR_VELOCITY) THEN
				State := SYS_STOP_PHASE;
			END_IF;
			
		
		SYS_WAIT_COUPLING:
			// IF THE AXIS ARE NOT MOVING THEN WE CAN SYNC THEM
			// Ensures that neither axis is currently powered/moving 
			// before safely enabling the master-slave coupling.
			IF (NOT CONVEYOR_POWER AND NOT KNIFE_POWER) THEN
				COUPLING	:= TRUE;
				State := SYS_IDLE;
			END_IF;
			
			// USED TO STOP THE MACHINE
			IF (BTN_STOP_MACHINE OR ERROR_VELOCITY) THEN
				State := SYS_STOP_PHASE;
			END_IF;
			
			
		SYS_IDLE:
			// STAYING HERE UNTIL BUTTON START IS PRESSED
			// Machine is ready and coupled. Waiting for the Start button.
			// Handles the blinking of the Start LED to prompt the operator.
			IF (NOT COUPLING) THEN
				
				// BLINKING GREEN LED (START)
				count := count +1;
				IF count>30 THEN
					count :=0;
					LedStart := NOT LedStart;
				END_IF;

				IF (BTN_START AND CONVEYOR_VELOCITY <> 0.0) THEN
					
					IF OLD_VELOCITY > 0 THEN
						OLD_VELOCITY := CONVEYOR_VELOCITY;
						
					ELSIF OLD_VELOCITY <= 0 THEN
						IF count>30 THEN
							count :=0;
							LedStart := NOT LedStart;
						END_IF;
					END_IF;
					
					OLD_POSITION := RATIO_NUMERATOR;
					CONVEYOR_ON := TRUE;
					count := 0;
					State := SYS_INITIALIZE;
				END_IF;
				
				IF ERROR_VELOCITY OR MpAxisBasic_Conveyor.Error OR MpAxisBasic_Knife.Error THEN
					LedStart := FALSE;
					State := SYS_ERROR_VELOCITY;
				END_IF;
				
				// USED TO STOP THE MACHINE
				IF (BTN_STOP_MACHINE OR ERROR_VELOCITY) AND CONVEYOR_ON THEN
					State := SYS_STOP_PHASE;
				END_IF;
				
			END_IF;
			
		SYS_INITIALIZE:	
			// Transitory state to set up UI (LEDs) before entering the main loop.
			
			// SETTING LEDS ON
			IF CONVEYOR_ON THEN
				// BOTHLEDS ARE ON TO SHOW THE TRANSIT FROM STOPPED TO RUNNING
				LedStart := TRUE;
				LedStop := TRUE;
				
				State := SYS_WAIT_PRODUCT;
			END_IF;
			
			IF NOT CONVEYOR_ON THEN
				State := SYS_IDLE;
			END_IF;
				
			// USED TO STOP THE MACHINE
			IF (BTN_STOP_MACHINE OR ERROR_VELOCITY) AND CONVEYOR_ON THEN
				State := SYS_STOP_PHASE;
			END_IF;
				
		SYS_WAIT_PRODUCT:
			// Main production loop. The conveyor is running.
			// It monitors dynamic velocity changes, pauses, and triggers.
			IF BTN_PAUSE OR STOP_REQ THEN
				STOPPED := TRUE;	// SET TO TRUE ONLY BY THE MASTER (CONV)
				
				State := SYS_PAUSE;
			END_IF;
			
			IF (CONVEYOR_VELOCITY <> OLD_VELOCITY  AND CONVEYOR_VELOCITY <=100) THEN  
				OLD_VELOCITY := CONVEYOR_VELOCITY;
				CHANGE_VELOCITY := TRUE;
				
			ELSIF (CONVEYOR_VELOCITY <> OLD_VELOCITY  AND CONVEYOR_VELOCITY >100) THEN
				ERROR_VELOCITY := TRUE;
				CONVEYOR_VELOCITY := 0;
				OLD_VELOCITY := CONVEYOR_VELOCITY;
				CHANGE_VELOCITY := TRUE;
				State := SYS_ERROR_VELOCITY;
				
			ELSIF MpAxisBasic_Conveyor.Error OR MpAxisBasic_Knife.Error THEN
				State := SYS_ERROR_VELOCITY;
				
			END_IF;
			
			
			IF RATIO_NUMERATOR <> OLD_POSITION THEN
				OLD_POSITION := RATIO_NUMERATOR;
				CHANGE_POSITION := TRUE;
			END_IF;
			
			// WHEN I PRESS THE TRIGGER BUTTON AND THE VELOCITY IS IN THE RIGHT RANGE (0, 100]
			// START THE CUTTING PROCESS
			IF (BTN_TRIGGER AND ALLOW_CUTTING) THEN
				CAM_IN := TRUE;
				LedTrigger := TRUE;
				State := SYS_WAIT_FOR_CUTTING;
			END_IF;
			
			// USED TO STOP THE MACHINE
			IF (BTN_STOP_MACHINE OR ERROR_VELOCITY) AND CONVEYOR_ON THEN
				State := SYS_STOP_PHASE;
			END_IF;

	
		SYS_WAIT_FOR_CUTTING:
		// Waits for the cam profile (cutting action) to finish physically.
			IF BTN_PAUSE THEN
				// stop var 
				STOP_REQ := TRUE;
			END_IF;
			

			IF (CONVEYOR_VELOCITY <> OLD_VELOCITY  AND CONVEYOR_VELOCITY >100) THEN
				ERROR_VELOCITY := TRUE;

				CONVEYOR_VELOCITY := 0;
				OLD_VELOCITY := CONVEYOR_VELOCITY;
				CHANGE_VELOCITY := TRUE;
				MpAxisBasic_Knife.MoveVelocity := FALSE;
				// CAM_IN := FALSE;
				State := SYS_ERROR_VELOCITY;
			END_IF;
			
			
			// WAIT FOR THE CUT TO BE OVER
			IF (NOT CAM_IN) THEN
				LedTrigger := FALSE;
				State := SYS_WAIT_PRODUCT;
			END_IF;
			
			// USED TO STOP THE MACHINE
			IF (BTN_STOP_MACHINE OR ERROR_VELOCITY) AND CONVEYOR_ON THEN
				State := SYS_STOP_PHASE;
			END_IF;
			

			
		
		SYS_ERROR_VELOCITY:
			// System halted due to overspeed or axis physical faults.
			// Blinks global error LED and waits for operator acknowledgment.
			CAM_IN := FALSE;
			IF ERROR_VELOCITY THEN
				count := count +1;
				IF count>30 THEN
					count :=0;
					LedErrorGlobal := NOT LedErrorGlobal;
				END_IF;
			END_IF;
			
			IF BTN_RESET AND NOT MpAxisBasic_Conveyor.Error AND NOT MpAxisBasic_Knife.Error AND CONVEYOR_VELOCITY > 0 AND CONVEYOR_VELOCITY <= 100 THEN
				
				ERROR_VELOCITY := FALSE;
				
				Recovery_Knife_Axis_Completed := TRUE;
				Recovery_Conveyor_Axis_Completed := TRUE;
				
				State := SYS_ERROR_RECOVERY;
			END_IF;
		
		SYS_ERROR_RECOVERY:
			// Transitory state to clean up variables before resuming operations.
			count:=0;
			LedErrorGlobal := FALSE;
			State := SYS_IDLE;
		
		SYS_STOP_PHASE:
			// Machine halted
			// Requires an explicit reset to ask axes for homing recovery.
			
			//Managing LEDs
			LedStop := FALSE;
			LedTrigger := FALSE;
			LedStart := FALSE;
			
			IF NOT BTN_RESET THEN
				count := count +1;
				IF count>30 THEN
					count :=0;
					LedErrorGlobal := NOT LedErrorGlobal;
				END_IF;
			END_IF;

			//Exiting condition
			IF (BTN_RESET AND NOT BTN_STOP_MACHINE) THEN

				RESTORE_PAUSE := TRUE;	// to manage the case pause->emergency stop on-> emergency stop off -> start 
				STOPPED := FALSE;
				
				// Flag to ask homing procedure
				CMD_ReturnToHome := TRUE;
				
				State := SYS_HOMING_RECOVERY;
			END_IF;
			
			
			IF (NOT (MpAxisBasic_Conveyor.Position <> ConveyorParameters.Home.Position)) AND NOT BTN_STOP_MACHINE THEN
				
				State := SYS_WAIT_START;
			END_IF;			
			
		SYS_HOMING_RECOVERY:
			// Waits for both master and slave axes to physically reach their
			// home positions before allowing the system to idle again.
			IF STATUS_Conveyor_AtHome AND STATUS_Knife_AtHome THEN
				//Reset confirmation for homed
				CMD_ReturnToHome := FALSE;
				
				LedErrorGlobal := FALSE;
				count := 0;
				RESTORE_PAUSE := FALSE;
				
				State := SYS_IDLE;
			END_IF;
				
			
		SYS_PAUSE:
			// Feed-hold state. Production paused without clearing tracking.
			// Awaits the Start button to resume.
			LedStop := TRUE;
			IF NOT BTN_PAUSE THEN
				count := count +1;
				IF count>30 THEN
					count :=0;
					LedStart := NOT LedStart;
				END_IF;
			END_IF;
			
			IF BTN_START THEN
				RESTORE_PAUSE := TRUE;
				
				STOP_REQ := FALSE;
				
				State := SYS_IDLE;
			END_IF;
			
			// USED TO STOP THE MACHINE
			IF (BTN_STOP_MACHINE OR ERROR_VELOCITY) AND CONVEYOR_ON THEN
				State := SYS_STOP_PHASE;
			END_IF;
			
			
			
		SYS_SHUTDOWN_PHASE:
		// Commences turning off axis power and disabling all UI outputs.
			// START THE SHUTDOWN PROCESS
			SHUTDOWN_CONVEYOR := TRUE;
			SHUTDOWN_KNIFE := TRUE;		
			
			LedStart := FALSE;
			LedTrigger := FALSE;
			LedStop := FALSE;
			LedErrorGlobal:= FALSE;
			CAM_IN := FALSE;
			
			State := SYS_SHUTDOWN;
		
		SYS_SHUTDOWN:
		// Waits for the lower-level axis tasks to confirm shutdown.
			IF (NOT SHUTDOWN_CONVEYOR AND NOT SHUTDOWN_KNIFE AND BTN_INIT) THEN
				State := SYS_WAIT_START;
			END_IF;
				
			
	END_CASE;
	
	
END_PROGRAM
