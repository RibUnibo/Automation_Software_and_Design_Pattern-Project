
PROGRAM _CYCLIC
	
	IF SHUTDOWN_CONVEYOR THEN
		// When the init button is turned off the shutdown begins
		State := CONV_SHUTDOWN_PHASE;
	END_IF;
	
	IF BTN_STOP_MACHINE OR ERROR_VELOCITY THEN
		MpAxisBasic_Conveyor.MoveVelocity := FALSE;
		CONVEYOR_ON := FALSE;
		State := CONV_STOPPED;
	END_IF;	
	
	CASE (State) OF
		
		CONV_WAIT_START:
			// Initial standby state. Waits for the MAIN program to authorize power.
			// Default state of the conveyor
			IF CONVEYOR_POWER THEN
				// CONVEYOR POWER is set to TRUE in the SYS_WAIT_START on the main.st file
				MpAxisBasic_Conveyor.Enable := TRUE;
				State := CONV_NOT_POWERED;
			END_IF;
		
		CONV_NOT_POWERED:
			// When the function block gives us the True output we set the power on the conveyor
			IF MpAxisBasic_Conveyor.Active THEN
				MpAxisBasic_Conveyor.Power := TRUE;
				State := CONV_WAIT_POWER;
			END_IF;
		
		CONV_WAIT_POWER:
			// When the fb gives us the true output we set the homing for the axis
			IF MpAxisBasic_Conveyor.PowerOn THEN
				MpAxisBasic_Conveyor.Home := TRUE;
				//Modifica dal cambio di MPAxisBasic_Conveyor dal main al programma del conveyor
				State := CONV_POWERED;
			END_IF;
			
		CONV_POWERED:
			// when the axis is homed we set the home var to false 
			// We set back the CONVEYOR_POWER in order to go to next state in the main.st file
			IF MpAxisBasic_Conveyor.IsHomed THEN
				MpAxisBasic_Conveyor.Home := FALSE;
				CONVEYOR_POWER := FALSE;
				State := CONV_READY;
			END_IF;
			
		CONV_READY:
			// Axis is on, referenced, and ready to move. 
			// Monitors for start commands and valid velocity thresholds.
			IF CONVEYOR_VELOCITY>100 THEN
				ERROR_VELOCITY := TRUE;
				State := CONV_ERROR_VELOCITY;
			END_IF;
			
			// When the start button is pressed we set the velocity and start the conveyor
			IF CONVEYOR_ON THEN
				MpAxisBasic_Conveyor.MoveVelocity := TRUE;
				ConveyorParameters.Velocity := CONVEYOR_VELOCITY;
				State := CONV_RUN;
			END_IF;
		
		CONV_RUN:
			// The conveyor is moving continuously. Handles on-the-fly 
			// velocity updates and pause requests.
			IF STOPPED THEN
				MpAxisBasic_Conveyor.MoveVelocity := FALSE;
				State := CONV_RESTORE_PAUSE;
			END_IF;
			
			// In nominal conditions the fsm remains in this state to listen to the changes of velocity
			IF CONVEYOR_VELOCITY <=0 OR CONVEYOR_VELOCITY > 100 THEN
				ALLOW_CUTTING := FALSE;
			END_IF;
			
			IF (CONVEYOR_VELOCITY >0 AND CONVEYOR_VELOCITY <= 100) THEN
				ALLOW_CUTTING := TRUE;
			END_IF;
			
			IF CHANGE_VELOCITY THEN
				Display := REAL_TO_INT(CONVEYOR_VELOCITY);		
				ConveyorParameters.Velocity := CONVEYOR_VELOCITY;
				ConveyorParameters.Acceleration := 200; 
				ConveyorParameters.Deceleration := 200;
				ConveyorParameters.Distance := 0;
				MpAxisBasic_Conveyor.Update := TRUE;
				State := CONV_UPDATE_VELOCITY;
			END_IF;
			
			
		CONV_UPDATE_VELOCITY:
			// When the UpdateDone output is true we set back the variables in order to actually
			// change the velocity
			IF MpAxisBasic_Conveyor.UpdateDone THEN
				MpAxisBasic_Conveyor.Update := FALSE;
				CHANGE_VELOCITY := FALSE;
				State := CONV_RUN;
			END_IF;

			
		CONV_RESTORE_PAUSE:
			// Feed-hold state. Axis is stopped until resume is requested.
			IF RESTORE_PAUSE THEN
				MpAxisBasic_Conveyor.MoveVelocity := TRUE;
				STOPPED := FALSE;
				RESTORE_PAUSE := FALSE;
				State := CONV_RUN;
			END_IF;
			
		
		CONV_ERROR_VELOCITY:
			// Error handling state. Halts the axis and waits for clearance.
			IF ERROR_VELOCITY THEN 
				MpAxisBasic_Conveyor.MoveVelocity := FALSE;

			END_IF;	
			
			IF NOT ERROR_VELOCITY THEN
				State := CONV_READY;
			END_IF;
			
			IF MpAxisBasic_Knife.Error OR MpAxisBasic_Conveyor.Error THEN	
				MpAxisBasic_Knife.MoveVelocity := FALSE;
				MpAxisBasic_Conveyor.MoveVelocity := FALSE;
			ELSIF NOT MpAxisBasic_Knife.Error AND NOT MpAxisBasic_Conveyor.Error THEN
				State := CONV_READY;
			END_IF;

			
		CONV_SHUTDOWN_PHASE:
			// Completely safely disables the axis power and turns off the block.
			MpAxisBasic_Conveyor.MoveVelocity := FALSE;
			CONVEYOR_ON := FALSE;
			MpAxisBasic_Conveyor.Power := FALSE;
			MpAxisBasic_Conveyor.Enable := FALSE;
			SHUTDOWN_CONVEYOR := FALSE;
			State := CONV_WAIT_START;
			
		CONV_STOPPED:
			// Emergency/Fault stop state. Waits for the MAIN program to demand a recovery.
			IF CMD_ReturnToHome THEN
				State := CONV_HOMING_RECOVERY;
			END_IF;
			
		CONV_HOMING_RECOVERY:	
			// Absolute positioning handshake. Moves the axis back to 0, 
			// tells MAIN it has arrived, and waits for MAIN to acknowledge.
			
			// 1. Set the target position to Home (0) and start the move
			ConveyorParameters.Position := ConveyorParameters.Home.Position;
			MpAxisBasic_Conveyor.MoveAbsolute := TRUE;
			
			// 2. When the axis arrives at 0, notify the MAIN program
			IF MpAxisBasic_Conveyor.InPosition THEN
				MpAxisBasic_Conveyor.MoveAbsolute := FALSE; // Drop the execution command
				STATUS_Conveyor_AtHome := TRUE;             // Raise the flag for MAIN
			END_IF;
			
			// 3. Wait for the MAIN program to acknowledge and drop the request
			IF NOT CMD_ReturnToHome THEN
				STATUS_Conveyor_AtHome := FALSE; // Drop my flag
				State := CONV_READY;             // Return to the ready mode
			END_IF;
		
		
	END_CASE;
	
	// [MAPP MOTION FUNCTION BLOCK CALL]
	// Assigning references and calling the core MpAxisBasic block.
	MpAxisBasic_Conveyor.Axis := ADR(gConveyor);
	MpAxisBasic_Conveyor.MpLink := ADR(gAxisConveyor);
	MpAxisBasic_Conveyor.Parameters := ADR(ConveyorParameters);
	
	ConveyorParameters.Home.Mode := mpAXIS_HOME_MODE_ABSOLUTE;
	ConveyorParameters.Home.Position := 0;
	
	MpAxisBasic_Conveyor();	
	
	 
END_PROGRAM
