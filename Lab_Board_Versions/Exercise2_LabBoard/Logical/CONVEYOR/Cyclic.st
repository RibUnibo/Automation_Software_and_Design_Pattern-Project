
PROGRAM _CYCLIC
	
(*	IF STOP THEN 
		State := CONV_STOP_PHASE;
	END_IF;*)
	
	IF SHUTDOWN_CONVEYOR THEN
		// When the init button is turned off the shutdown begins
		State := CONV_SHUTDOWN_PHASE;
	END_IF;
	
	IF BTN_STOP_MACHINE OR ERROR_VELOCITY THEN
		MpAxisBasic_Conveyor.MoveVelocity := FALSE;
		CONVEYOR_ON := FALSE;
		State := CONV_STOPPED;
	END_IF;	

//	CONV_POS := MpAxisBasic_Conveyor.Position;
	
	CASE (State) OF
		
		CONV_WAIT_START:
//			IF SHUTDOWN_CONVEYOR THEN
//				// When the init button is turned off the shutdown begins
//				State := CONV_SHUTDOWN_PHASE;
//			END_IF;
			
			// Default state of the conveyor
			IF CONVEYOR_POWER THEN
				// CONVEYOR POWER is set to TRUE in the SYS_WAIT_START on the main.st file
				MpAxisBasic_Conveyor.Enable := TRUE;
				State := CONV_NOT_POWERED;
			END_IF;
			
			// USED TO STOP THE MACHINE
//			IF BTN_STOP_MACHINE OR ERROR_VELOCITY THEN
//				MpAxisBasic_Conveyor.MoveVelocity := FALSE;
//				CONVEYOR_ON := FALSE;
//				State := CONV_STOPPED;
//			END_IF;	
		
		CONV_NOT_POWERED:
			// When the function block gives us the True output we set the power on the conveyor
			IF MpAxisBasic_Conveyor.Active THEN
				MpAxisBasic_Conveyor.Power := TRUE;
				State := CONV_WAIT_POWER;
			END_IF;
			
			// USED TO STOP THE MACHINE
//			IF BTN_STOP_MACHINE OR ERROR_VELOCITY THEN
//				MpAxisBasic_Conveyor.MoveVelocity := FALSE;
//				CONVEYOR_ON := FALSE;
//				State := CONV_STOPPED;
//			END_IF;	
		
		CONV_WAIT_POWER:
			// When the fb gives us the true output we set the homing for the axis
			IF MpAxisBasic_Conveyor.PowerOn THEN
				MpAxisBasic_Conveyor.Home := TRUE;
				//Modifica dal cambio di MPAxisBasic_Conveyor dal main al programma del conveyor
				State := CONV_POWERED;
			END_IF;
			
			// USED TO STOP THE MACHINE
//			IF BTN_STOP_MACHINE OR ERROR_VELOCITY THEN
//				MpAxisBasic_Conveyor.MoveVelocity := FALSE;
//				CONVEYOR_ON := FALSE;
//				State := CONV_STOPPED;
//			END_IF;	
			
			
		CONV_POWERED:
			// when the axis is homed we set the home var to false 
			// We set back the CONVEYOR_POWER in order to go to next state in the main.st file
			IF MpAxisBasic_Conveyor.IsHomed THEN
				MpAxisBasic_Conveyor.Home := FALSE;
				CONVEYOR_POWER := FALSE;
				State := CONV_READY;
			END_IF;
			
			// USED TO STOP THE MACHINE
//			IF BTN_STOP_MACHINE OR ERROR_VELOCITY THEN
//				MpAxisBasic_Conveyor.MoveVelocity := FALSE;
//				CONVEYOR_ON := FALSE;
//				State := CONV_STOPPED;
//			END_IF;	
			
		CONV_READY:
			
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
			
			
			
			// USED TO STOP THE MACHINE
//			IF BTN_STOP_MACHINE OR ERROR_VELOCITY THEN
//				MpAxisBasic_Conveyor.MoveVelocity := FALSE;
//				CONVEYOR_ON := FALSE;
//				State := CONV_STOPPED;
//			END_IF;	
		
		CONV_RUN:
			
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
				Display := REAL_TO_INT(CONVEYOR_VELOCITY);		// DA VERIFICARE SE IL DISPLAY MOSTRA LA VELOCITà MODIFICATA<------------
				ConveyorParameters.Velocity := CONVEYOR_VELOCITY;
				ConveyorParameters.Acceleration := 200; 	// DA VERIFICARE <------------
				ConveyorParameters.Deceleration := 200;
				ConveyorParameters.Distance := 0;
				MpAxisBasic_Conveyor.Update := TRUE;
				State := CONV_UPDATE_VELOCITY;
			END_IF;
			
			// USED TO STOP THE MACHINE
//			IF BTN_STOP_MACHINE OR ERROR_VELOCITY THEN
//				MpAxisBasic_Conveyor.MoveVelocity := FALSE;
//				CONVEYOR_ON := FALSE;
//				State := CONV_STOPPED;
//			END_IF;	
			
		CONV_UPDATE_VELOCITY:
			// When the UpdateDone output is true we set back the variables in order to actually
			// change the velocity
			IF MpAxisBasic_Conveyor.UpdateDone THEN
				MpAxisBasic_Conveyor.Update := FALSE;
				CHANGE_VELOCITY := FALSE;
				State := CONV_RUN;
			END_IF;
			
			// USED TO STOP THE MACHINE
//			IF BTN_STOP_MACHINE OR ERROR_VELOCITY THEN
//				MpAxisBasic_Conveyor.MoveVelocity := FALSE;
//				CONVEYOR_ON := FALSE;
//				State := CONV_STOPPED;
//			END_IF;	
			
			
		CONV_RESTORE_PAUSE:
			IF RESTORE_PAUSE THEN
				MpAxisBasic_Conveyor.MoveVelocity := TRUE;
				STOPPED := FALSE;
				RESTORE_PAUSE := FALSE;
				State := CONV_RUN;
			END_IF;
			
			// USED TO STOP THE MACHINE
//			IF BTN_STOP_MACHINE OR ERROR_VELOCITY THEN
//				MpAxisBasic_Conveyor.MoveVelocity := FALSE;
//				CONVEYOR_ON := FALSE;
//				State := CONV_STOPPED;
//			END_IF;	
		
		CONV_ERROR_VELOCITY:
			IF ERROR_VELOCITY THEN 
				MpAxisBasic_Conveyor.MoveVelocity := FALSE;
			/////////////////////////////////////////
				// GESTIONE DEGLI ALLARMI
			/////////////////////////////////////////
			END_IF;	
			
			IF NOT ERROR_VELOCITY THEN
				State := CONV_READY;
			END_IF;
			
			IF MpAxisBasic_Knife.Error OR MpAxisBasic_Conveyor.Error THEN	//<----- PER ORA SONO GESTITI NELLO STESSO MODO MA VALUTARE SE GESTIRLI IN MODO DIVERSO DOPO QUELLO CHE HA DETTTO PALI
				MpAxisBasic_Knife.MoveVelocity := FALSE;
				MpAxisBasic_Conveyor.MoveVelocity := FALSE;
			ELSIF NOT MpAxisBasic_Knife.Error AND NOT MpAxisBasic_Conveyor.Error THEN
				State := CONV_READY;		//<------IN READY VA BENE IL RIMANDO ???
			END_IF;

/////////////////////////////////////////////////
	(*	CONV_STOP_PHASE:
			MpAxisBasic_Conveyor.MoveVelocity := FALSE;
			CONVEYOR_ON := FALSE;
			STOP := FALSE;
			State := CONV_READY;*)		// sicuri che si vada in ready?? 
/////////////////////////////////////////////////
			
		CONV_SHUTDOWN_PHASE:
			MpAxisBasic_Conveyor.MoveVelocity := FALSE;
			CONVEYOR_ON := FALSE;
			MpAxisBasic_Conveyor.Power := FALSE;
			MpAxisBasic_Conveyor.Enable := FALSE;
			SHUTDOWN_CONVEYOR := FALSE;
			State := CONV_WAIT_START;
			
		CONV_STOPPED:
			//IF Recovery_Conveyor_Axis_Completed OR CMD_ReturnToHome THEN
			IF CMD_ReturnToHome THEN
				//Recovery_Conveyor_Axis_Completed := FALSE;
				//State := CONV_READY;
				State := CONV_HOMING_RECOVERY;
			END_IF;
			
		CONV_HOMING_RECOVERY:	
			// 1. Imposto la quota a 0 e avvio il posizionamento
			ConveyorParameters.Position := ConveyorParameters.Home.Position;
			MpAxisBasic_Conveyor.MoveAbsolute := TRUE;
			
			// 2. Quando l'asse arriva a 0, avviso il MAIN
			IF MpAxisBasic_Conveyor.InPosition THEN
				MpAxisBasic_Conveyor.MoveAbsolute := FALSE; // Scarico il blocco
				STATUS_Conveyor_AtHome := TRUE;             // Alzo la bandierina per il MAIN
			END_IF;
			
			// 3. Aspetto che il MAIN mi risponda abbassando la sua richiesta
			IF NOT CMD_ReturnToHome THEN
				STATUS_Conveyor_AtHome := FALSE; // Abbasso la mia bandierina
				State := CONV_READY;             // Torno in modalità pronto!
			END_IF;
		
		
	END_CASE;
	
	
	MpAxisBasic_Conveyor.Axis := ADR(gConveyor);
	MpAxisBasic_Conveyor.MpLink := ADR(gAxisConveyor);
	MpAxisBasic_Conveyor.Parameters := ADR(ConveyorParameters);
	
	ConveyorParameters.Home.Mode := mpAXIS_HOME_MODE_ABSOLUTE;
	ConveyorParameters.Home.Position := 0;
	
	MpAxisBasic_Conveyor();
//	MpAxisCoupling_Knife();
		
	
	 
END_PROGRAM
