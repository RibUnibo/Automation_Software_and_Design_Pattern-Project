
PROGRAM _CYCLIC
	
	IF SHUTDOWN_KNIFE THEN
		State := KN_SHUTDOWN_PHASE;
	END_IF;
	
	// USED TO STOP THE MACHINE
	IF BTN_STOP_MACHINE OR ERROR_VELOCITY THEN
		MpAxisBasic_Knife.MoveVelocity := FALSE;
		MpAxisCoupling_Knife.Cam := FALSE; // Sgancia la camma in emergenza!
		CAM_IN := FALSE;
		State := KN_STOPPED;
	END_IF;
	
	CASE (State) OF
		KN_WAIT_START:
			IF KNIFE_POWER THEN
				MpAxisBasic_Knife.Enable := TRUE;
				State := KN_NOT_POWERED;
			END_IF;
		
		KN_NOT_POWERED:
			IF MpAxisBasic_Knife.Active THEN
				MpAxisBasic_Knife.Power := TRUE;
				State := KN_WAIT_POWER;
			END_IF;
			
		KN_WAIT_POWER:
			IF MpAxisBasic_Knife.PowerOn THEN
				MpAxisBasic_Knife.Home := TRUE;
				State := KN_POWERED;
			END_IF;
		
		KN_POWERED:
			IF MpAxisBasic_Knife.IsHomed THEN
				MpAxisBasic_Knife.Home := FALSE;
				KNIFE_POWER := FALSE;
				State := KN_WAIT_COUPLING;
			END_IF;
		
		KN_WAIT_COUPLING:
			IF COUPLING THEN
				MpAxisCoupling_Knife.Enable := TRUE;
				State := KN_COUPLING_NOT_ACTIVE;
			END_IF;
		
		KN_COUPLING_NOT_ACTIVE:
			IF MpAxisCoupling_Knife.Active THEN
				State := KN_COUPLING_READY;
			END_IF;
		
		KN_COUPLING_READY:
			IF MpAxisCoupling_Knife.Info.MasterReady AND MpAxisCoupling_Knife.Info.SlaveReady THEN
				COUPLING := FALSE;
				State := KN_READY;
			END_IF;
			
		KN_READY:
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
			IF MpAxisCoupling_Knife.UpdateDone THEN
				MpAxisCoupling_Knife.Update := FALSE;
				CHANGE_POSITION := FALSE;
				State := KN_READY;
			END_IF;
			
		KN_CUTTING_PHASE:
			// VEDI SOLUZIONE PIù ROBUSTA CON .INSYNC
			IF (ABS(MpAxisBasic_Knife.Velocity) > 0 AND NOT ERROR_VELOCITY) THEN
			MpAxisCoupling_Knife.Cam := FALSE;
				State := KN_CUTTING_DONE;
			END_IF;
		
		KN_CUTTING_DONE:
			IF (NOT MpAxisCoupling_Knife.CommandBusy) THEN
				CAM_IN := FALSE;
				State := KN_READY;
			END_IF;
			
		
		KN_SHUTDOWN_PHASE:
			MpAxisBasic_Knife.Power := FALSE;
			MpAxisBasic_Knife.Enable := FALSE ;
			MpAxisCoupling_Knife.Enable := FALSE;
			SHUTDOWN_KNIFE := FALSE;
			State := KN_WAIT_START;
			
		KN_STOPPED:
			//IF Recovery_Knife_Axis_Completed OR CMD_ReturnToHome THEN
			IF CMD_ReturnToHome THEN
				//Recovery_Knife_Axis_Completed := FALSE;
				//State := KN_READY;
				State := KN_HOMING_RECOVERY;
			END_IF;
		
		KN_HOMING_RECOVERY:
			// Prima di muovere un asse slave in posizionamento assoluto,
			// forziamo la camma a FALSE per sganciarlo in modo sicuro dal master.
			MpAxisCoupling_Knife.Cam := FALSE;
		
			// 1. Imposto la quota a 0 e avvio il posizionamento
			KnifeParameters.Position := KnifeParameters.Home.Position;
			MpAxisBasic_Knife.MoveAbsolute := TRUE;
			
			// 2. Quando l'asse arriva a 0, avviso il MAIN
			IF MpAxisBasic_Knife.InPosition THEN
				MpAxisBasic_Knife.MoveAbsolute := FALSE; // Scarico il blocco
				STATUS_Knife_AtHome := TRUE;             // Alzo la bandierina per il MAIN
			END_IF;
			
			// 3. Aspetto che il MAIN mi risponda abbassando la sua richiesta
			IF NOT CMD_ReturnToHome THEN
				STATUS_Knife_AtHome := FALSE; // Abbasso la mia bandierina
				State := KN_READY;            // Torno in modalità pronto!
			END_IF;
		
	END_CASE;
		
	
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
