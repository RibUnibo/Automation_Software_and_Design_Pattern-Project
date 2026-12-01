PROGRAM _CYCLIC
//--------------------------------------------------
// LED OUTPUTS
//--------------------------------------------------
	ComTCP_SimOutputs.White_light_Key  := LedRun;
	ComTCP_SimOutputs.Yellow_light_Key := LedRunning;
	ComTCP_SimOutputs.Stop_light_Key   := LedError;

	//--------------------------------------------------
	// AXIS POSITIONS — in gradi!
	//--------------------------------------------------
	ComTCP_SimOutputs.Shaft_0_ACT_POS := ConveyorAxis.ActualPosDeg;
	ComTCP_SimOutputs.Shaft_1_ACT_POS := AxisKnife.ActualPosDeg;

END_PROGRAM