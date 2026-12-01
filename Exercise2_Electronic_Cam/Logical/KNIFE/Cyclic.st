
PROGRAM _CYCLIC
	
	IF SHUTDOWN_KNIFE THEN
		State := KN_SHUTDOWN_PHASE;
	END_IF;
	
	// USED TO STOP THE MACHINE
	IF BTN_STOP_MACHINE OR ERROR_VELOCITY THEN
		MpAxisBasic_Knife.MoveVelocity := FALSE;
		MpAxisCoupling_Knife.Cam := FALSE;
		CAM_IN := FALSE;
		State := KN_STOPPED;
	END_IF;
	
	CASE (State) OF
		KN_WAIT_START:
		// Initial standby state. Waits for the MAIN program to authorize power.
			IF KNIFE_POWER THEN
				MpAxisBasic_Knife.Enable := TRUE;
				State := KN_NOT_POWERED;
			END_IF;
		
		KN_NOT_POWERED:
		// Waits for the axis function block to acknowledge the Enable command.
			IF MpAxisBasic_Knife.Active THEN
				MpAxisBasic_Knife.Power := TRUE;
				State := KN_WAIT_POWER;
			END_IF;
			
		KN_WAIT_POWER:
		// Waits for the physical drive to turn on, then requests homing.
			IF MpAxisBasic_Knife.PowerOn THEN
				MpAxisBasic_Knife.Home := TRUE;
				State := KN_POWERED;
			END_IF;
		
		KN_POWERED:
		// Waits for the homing procedure to finish successfully.
			IF MpAxisBasic_Knife.IsHomed THEN
				MpAxisBasic_Knife.Home := FALSE;
				KNIFE_POWER := FALSE;
				State := KN_WAIT_COUPLING;
			END_IF;
		
		KN_WAIT_COUPLING:
		// Enables the coupling function block (Cam/Gear) to link this slave axis to the master.
			IF COUPLING THEN
				MpAxisCoupling_Knife.Enable := TRUE;
				State := KN_COUPLING_NOT_ACTIVE;
			END_IF;
		
		KN_COUPLING_NOT_ACTIVE:
		// Waits for the coupling function block to become active.
			IF MpAxisCoupling_Knife.Active THEN
				State := KN_COUPLING_READY;
			END_IF;
		
		KN_COUPLING_READY:
			// Cross-checks that both the Master axis and the Slave axis 
			// are fully ready for synchronized motion.
			IF MpAxisCoupling_Knife.Info.MasterReady AND MpAxisCoupling_Knife.Info.SlaveReady THEN
				COUPLING := FALSE;
				State := KN_READY;
			END_IF;
			
		KN_READY:
			// Idle state during normal operation. 
			// Listens for parameter updates or cut trigger commands.
			IF CHANGE_POSITION THEN
				CouplingParameters.RatioNumerator := RATIO_NUMERATOR;
				MpAxisCoupling_Knife.Update := TRUE;
				State := KN_UPDATE_POSITION;
			END_IF;
			
			IF CAM_IN THEN
				CouplingParameters.Cam.MasterStartPosition := MpAxisBasic_Conveyor.Position + OFFSET;	// VERIFICA OFFSET <---------------
				MpAxisCoupling_Knife.Cam := TRUE;
				State := KN_CUTTING_PHASE;
			END_IF;
		
		KN_UPDATE_POSITION:
		// Waits for the drive to acknowledge the new coupling parameters.
			IF MpAxisCoupling_Knife.UpdateDone THEN
				MpAxisCoupling_Knife.Update := FALSE;
				CHANGE_POSITION := FALSE;
				State := KN_READY;
			END_IF;
			
		KN_CUTTING_PHASE:
			// Executes a "Single-Shot" cam. As soon as the knife physically starts moving,
			// the Cam command is dropped so it won't repeat a second cut automatically.
			IF (ABS(MpAxisBasic_Knife.Velocity) > 0 AND NOT ERROR_VELOCITY) THEN
			MpAxisCoupling_Knife.Cam := FALSE;
				State := KN_CUTTING_DONE;
			END_IF;
		
		KN_CUTTING_DONE:
		// Waits for the coupling block to finish executing the cut profile.
			IF (NOT MpAxisCoupling_Knife.CommandBusy) THEN
				CAM_IN := FALSE;
				State := KN_READY;
			END_IF;
			
		
		KN_SHUTDOWN_PHASE:
		// Safely disables axis power, basic enable, and coupling enable.
			MpAxisBasic_Knife.Power := FALSE;
			MpAxisBasic_Knife.Enable := FALSE ;
			MpAxisCoupling_Knife.Enable := FALSE;
			SHUTDOWN_KNIFE := FALSE;
			State := KN_WAIT_START;
			
		KN_STOPPED:
		// Emergency/Fault stop state. Waits for the MAIN program to demand a recovery.
			IF CMD_ReturnToHome THEN
				State := KN_HOMING_RECOVERY;
			END_IF;
		
		KN_HOMING_RECOVERY:
			// Absolute positioning handshake. Moves the axis back to 0, 
			// tells MAIN it has arrived, and waits for MAIN to acknowledge.
			MpAxisCoupling_Knife.Cam := FALSE;
		
			// 1. Set the target position to Home (0) and start the move
			KnifeParameters.Position := KnifeParameters.Home.Position;
			MpAxisBasic_Knife.MoveAbsolute := TRUE;
			
			// 2. When the axis arrives at 0, notify the MAIN program
			IF MpAxisBasic_Knife.InPosition THEN
				MpAxisBasic_Knife.MoveAbsolute := FALSE; // Drop the execution command
				STATUS_Knife_AtHome := TRUE;             // Raise the flag for MAIN
			END_IF;
			
			// 3. Wait for the MAIN program to acknowledge and drop the request
			IF NOT CMD_ReturnToHome THEN
				STATUS_Knife_AtHome := FALSE; // Drop my flag
				State := KN_READY;            // Return to the ready mode
			END_IF;
		
	END_CASE;
		
	// [MAPP MOTION FUNCTION BLOCKS CALLS]
	// Assigning references and calling the core MpAxisBasic and MpAxisCoupling blocks.
	MpAxisBasic_Knife.Axis := ADR(gKnife);
	MpAxisBasic_Knife.MpLink := ADR(gAxisKnife);
	MpAxisBasic_Knife.Parameters := ADR(KnifeParameters);
	
	KnifeParameters.Home.Mode := mpAXIS_HOME_MODE_ABSOLUTE;
	KnifeParameters.Home.Position := 0;
	
	MpAxisCoupling_Knife.MpLinkMaster := ADR(gAxisConveyor);
	MpAxisCoupling_Knife.MpLink := ADR(gAxisKnife);
	MpAxisCoupling_Knife.Parameters := ADR(CouplingParameters);
	
	
	MpAxisBasic_Knife();
	MpAxisCoupling_Knife();
	 
END_PROGRAM
