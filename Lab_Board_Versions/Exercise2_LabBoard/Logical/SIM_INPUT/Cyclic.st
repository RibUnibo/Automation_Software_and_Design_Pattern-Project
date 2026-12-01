
PROGRAM _CYCLIC
	
	//BTN_INIT := ComTCP_SimInputs.Emergency_Button_ButtonToggle;

	BTN_STOP_MACHINE := ComTCP_SimInputs.Emergency_Button_ButtonToggle;
	
	BTN_PAUSE := ComTCP_SimInputs.Yellow_Button_ButtonPress;
	
	BTN_START := ComTCP_SimInputs.Start_Button_ButtonPress;
	
	BTN_TRIGGER := ComTCP_SimInputs.White_Button_ButtonPress;	
	
	BTN_RESET := ComTCP_SimInputs.Stop_Button_ButtonPress;
	
	
	// TO MANAGE SIMULATION OR REAL HW
	IF SIMULATION THEN
		KNOB_MAX_VALUE := 2.09439588;
		RawKnob := ComTCP_SimInputs.Knob_0_AXIS;
	ELSE
		KNOB_MAX_VALUE := 32767.0;
		RawKnob := CHANGE_VELOCITY_RATIO;
	END_IF;
	
	// Leggi la manopola

	
	// Limita i valori
	IF RawKnob < 0.0 THEN
		RawKnob := 0.0;
	ELSIF RawKnob > KNOB_MAX_VALUE THEN
		RawKnob := KNOB_MAX_VALUE;
	END_IF;
	
	CONVEYOR_VELOCITY := (RawKnob / KNOB_MAX_VALUE) * 100.0;
	
END_PROGRAM
