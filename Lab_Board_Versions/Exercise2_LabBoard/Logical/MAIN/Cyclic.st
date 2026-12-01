
PROGRAM _CYCLIC
	
////// PLC POWER SWITCHED ON ////////
	
//	// USED TO STOP THE MACHINE
//	IF (BTN_STOP_MACHINE OR ERROR_VELOCITY) AND CONVEYOR_ON THEN
//		State := SYS_STOP_PHASE;
//	END_IF;
//	

	IF NOT BTN_INIT THEN
		State := SYS_SHUTDOWN_PHASE;
//	END_IF;

	
/////////////////////////////////////
	
	CASE (State) OF
//		SYS_WAIT_START:
		
//			IF NOT BTN_INIT THEN
//				State := SYS_SHUTDOWN_PHASE;
//			END_IF;
			
			IF BTN_INIT THEN
				CONVEYOR_POWER := TRUE;
				KNIFE_POWER := TRUE;
				State := SYS_WAIT_COUPLING;
			END_IF;
			
			// USED TO STOP THE MACHINE
			IF (BTN_STOP_MACHINE OR ERROR_VELOCITY) THEN
				State := SYS_STOP_PHASE;
			END_IF;
			
		
		SYS_WAIT_COUPLING:
			// IF THE AXIS ARE NOT MOVING THEN WE CAN SYNC THEM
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
			IF (NOT COUPLING) THEN
				
				// BLINKING GREEN LED (START)
				count := count +1;
				IF count>30 THEN
					count :=0;
					LedStart := NOT LedStart;
				END_IF;

				// AGGIUNGERE ERROR VELOCITY
				// IF (BTN_START AND NOT (MpAxisBasic_Conveyor.Position <> ConveyorParameters.Home.Position )) THEN
				IF (BTN_START AND CONVEYOR_VELOCITY <> 0.0) THEN
					// INIZIALIZE THE VELOCITY AND POSITION
					// CHECK IF THE VELOCITY AFTER THE "RESTART" AFTER AN ERROR IS GREATER THAN 0 OTHERWISE 
					// MAKES NO SENSE IN CONDSIDERING IT ACTIVE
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
			// SETTING LEDS ON
			IF CONVEYOR_ON THEN
				// BOTHLEDS ARE ON TO SHOW THE TRANSIT FROM STOPPED TO RUNNING <-----------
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
			
			IF BTN_PAUSE OR STOP_REQ THEN
				STOPPED := TRUE;	// SET TO TRUE ONLY BY THE MASTER (CONV)
				
				State := SYS_PAUSE;
			END_IF;
			
			IF (CONVEYOR_VELOCITY <> OLD_VELOCITY  AND CONVEYOR_VELOCITY <=100) THEN  
				OLD_VELOCITY := CONVEYOR_VELOCITY;
				CHANGE_VELOCITY := TRUE;
				
			ELSIF (CONVEYOR_VELOCITY <> OLD_VELOCITY  AND CONVEYOR_VELOCITY >100) THEN
				ERROR_VELOCITY := TRUE;
				// A CHE VELOCITa ANDARE QUANDO SIAMO IN ERRORE???
				// CONVEYOR_VELOCITY := 100;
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
			
			/// AGGIUNTO ALL'ULTIMO DA CONTROLLARE MEGLIO STO FLUSSO
			//////////
	
		SYS_WAIT_FOR_CUTTING:
			
			IF BTN_PAUSE THEN
				// stop var 
				STOP_REQ := TRUE;
			END_IF;
			

			IF (CONVEYOR_VELOCITY <> OLD_VELOCITY  AND CONVEYOR_VELOCITY >100) THEN
				ERROR_VELOCITY := TRUE;
				// A CHE VELOCIT� ANDARE QUANDO SIAMO IN ERRORE???
				// CONVEYOR_VELOCITY := 100;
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
			count:=0;
			// ALLOW_RECOVERY := FALSE;
			LedErrorGlobal := FALSE;
			State := SYS_IDLE;
		
		SYS_STOP_PHASE:
			//Managing LEDs
			LedStop := FALSE;
			LedTrigger := FALSE;
			LedErrorGlobal := TRUE;
			LedStart := FALSE;
			

			//Exiting condition
			IF (BTN_RESET AND NOT BTN_STOP_MACHINE) THEN

				//Recovery_Knife_Axis_Completed := TRUE;
				//Recovery_Conveyor_Axis_Completed := TRUE;
				RESTORE_PAUSE := TRUE;	// to manage the case pause->emergency stop on-> emergency stop off -> start 
				STOPPED := FALSE;
				ERROR_VELOCITY := FALSE;
				
				// Flag to ask homing procedure
				CMD_ReturnToHome := TRUE;
				State := SYS_HOMING_RECOVERY;
			END_IF;
			
			
			IF (NOT (MpAxisBasic_Conveyor.Position <> ConveyorParameters.Home.Position)) AND NOT BTN_STOP_MACHINE THEN
				// State := SYS_IDLE;
				State := SYS_WAIT_START;
			END_IF;
		
			
		SYS_HOMING_RECOVERY:
			
			IF STATUS_Conveyor_AtHome AND STATUS_Knife_AtHome THEN
				//Reset confirmation for homed
				CMD_ReturnToHome := FALSE;
				
				LedErrorGlobal := FALSE;
				count := 0;
				RESTORE_PAUSE := FALSE;
				
				//State := SYS_WAIT_START;
				State := SYS_IDLE;
			END_IF;
				
//			count:=0;
//			// ALLOW_RECOVERY := FALSE;
//			LedErrorGlobal := FALSE;
//			RESTORE_PAUSE := FALSE;	// Reset the recovery flag after homing is done
//
//			// wait for the positions to be at 0.0
//			MpAxisBasic_Conveyor.MoveAbsolute := FALSE;
//			MpAxisBasic_Knife.MoveAbsolute := FALSE;
//
//			State := SYS_IDLE;
			
		SYS_PAUSE:
			
			IF NOT BTN_PAUSE THEN
				count := count +1;
				IF count>30 THEN
					count :=0;
					LedStart := NOT LedStart;
					LedStop := NOT LedStop;
				END_IF;
			END_IF;
			
			//			IF (BTN_RESET AND ALLOW_RECOVERY) THEN	// <------ CONDIZIONE PER CUI TORNIAMO A MUOVERCI
			IF BTN_START THEN
				RESTORE_PAUSE := TRUE;
				
				STOP_REQ := FALSE;
				//Recovery_Knife_Axis_Completed := TRUE;
				//Recovery_Conveyor_Axis_Completed := TRUE;
				
				State := SYS_IDLE;
			END_IF;
			
			// USED TO STOP THE MACHINE
			IF (BTN_STOP_MACHINE OR ERROR_VELOCITY) AND CONVEYOR_ON THEN
				State := SYS_STOP_PHASE;
			END_IF;
			
			
			
		SYS_SHUTDOWN_PHASE:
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
			// CHECK FOR THE AXIS TO BE OFF AND GO BACK TO THE BEGINNING
			IF (NOT SHUTDOWN_CONVEYOR AND NOT SHUTDOWN_KNIFE AND BTN_INIT) THEN
				State := SYS_WAIT_START;
			END_IF;
				
			
	END_CASE;
	
	
END_PROGRAM
