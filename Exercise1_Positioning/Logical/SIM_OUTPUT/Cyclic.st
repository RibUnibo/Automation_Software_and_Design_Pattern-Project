PROGRAM _CYCLIC
	// push the lamp states out to the sim panel
	ComTCP_SimOutputs.White_light_Key  := LedRun;
	ComTCP_SimOutputs.Yellow_light_Key := LedRunning;
	ComTCP_SimOutputs.Stop_light_Key   := LedError;

	// feed the axis positions back to the sim (degrees!)
	ComTCP_SimOutputs.Shaft_0_ACT_POS := ConveyorAxis.ActualPosDeg;
	ComTCP_SimOutputs.Shaft_1_ACT_POS := AxisKnife.ActualPosDeg;

END_PROGRAM
