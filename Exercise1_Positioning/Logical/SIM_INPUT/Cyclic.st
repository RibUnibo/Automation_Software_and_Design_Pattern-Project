PROGRAM _CYCLIC

	// figure out if we're on the simulator or the real board.
	// DiagCpuIsSimulated() (AsIODiag):  >0 = Industrial Physics,  0 = physical basetta.
	// SimOverride = TRUE forces sim (safe default); FALSE lets the diag call decide.
	// to run the real basetta, set SimOverride := FALSE in the watch window.
	//IsSimulated := SimOverride OR (DiagCpuIsSimulated() > 0);
	IsSimulated := (DiagCpuIsSimulated() > 0);

	IF IsSimulated THEN

		// ===== SIMULATION (Industrial Physics) =====

		// keep the HMI setpoints inside their valid range (sim only)
		IF HMI_MaxConveyorVel < 0.0 THEN HMI_MaxConveyorVel := 0.0; END_IF;
		IF HMI_MaxConveyorVel > MaxConveyorCeiling THEN HMI_MaxConveyorVel := MaxConveyorCeiling; END_IF;
		IF HMI_ReqConveyorVel < 0.0 THEN HMI_ReqConveyorVel := 0.0; END_IF;
		IF HMI_ReqConveyorVel > MaxConveyorCeiling THEN HMI_ReqConveyorVel := MaxConveyorCeiling; END_IF;
		IF HMI_ReqKnifeVel < 0.0 THEN HMI_ReqKnifeVel := 0.0; END_IF;
		IF HMI_ReqKnifeVel > MaxKnifeVel THEN HMI_ReqKnifeVel := MaxKnifeVel; END_IF;

		// buttons: take the sim panel OR the HMI button, whichever fires
		BtnStart   := ComTCP_SimInputs.Start_Button_ButtonPress OR HMI_Start;
		BtnPower   := ComTCP_SimInputs.Yellow_Button_ButtonPress OR HMI_Power;
		BtnStop    := ComTCP_SimInputs.Emergency_Button_ButtonToggle OR HMI_Stop;
		ConfirmBtn := ComTCP_SimInputs.White_Button_ButtonPress OR HMI_Confirm;
		BtnError   := ComTCP_SimInputs.Stop_Button_ButtonPress OR HMI_Error;

		// max value the sim knob outputs (2.09439588 rad = 120 deg, IP's default)
		KNOB_SIM_MAX := 2.09439588;

		// knob 1 -> MaxConveyorVel (0..MaxConveyorCeiling), knob 2 -> RequestedKnifeVel (0..MaxKnifeVel)
		IF KnobMaxActive AND NOT MaxConveyorLocked THEN

			// knob 1 (conveyor ceiling): read + clamp
			RawKnob1 := ComTCP_SimInputs.Knob_1_AXIS;
			IF RawKnob1 < 0.0 THEN RawKnob1 := 0.0; END_IF;
			IF RawKnob1 > KNOB_SIM_MAX THEN RawKnob1 := KNOB_SIM_MAX; END_IF;

			// straight proportion (HMI already holds the scaled value)
			MaxConveyorVel := HMI_MaxConveyorVel;
			IF MaxConveyorVel > MaxConveyorCeiling THEN MaxConveyorVel := MaxConveyorCeiling; END_IF;
			IF MaxConveyorVel < 0.0 THEN MaxConveyorVel := 0.0; END_IF;
			HMI_MaxConveyorVel := MaxConveyorVel;


			// knob 2 (knife speed): read + clamp
			RawKnob2 := ComTCP_SimInputs.Knob_2_AXIS;
			IF RawKnob2 < 0.0 THEN RawKnob2 := 0.0; END_IF;
			IF RawKnob2 > KNOB_SIM_MAX THEN RawKnob2 := KNOB_SIM_MAX; END_IF;

			// straight proportion
			RequestedKnifeVel := HMI_ReqKnifeVel;
			IF RequestedKnifeVel > MaxKnifeVel THEN RequestedKnifeVel := MaxKnifeVel; END_IF;
			IF RequestedKnifeVel < 0.0 THEN RequestedKnifeVel := 0.0; END_IF;
			HMI_ReqKnifeVel := RequestedKnifeVel;

		END_IF;

		// knob 0 -> RequestedConveyorVel (0..MaxConveyorVel)
		IF KnobVelActive THEN

			// knob 0 (conveyor speed): read + clamp
			RawKnob0 := ComTCP_SimInputs.Knob_0_AXIS;
			IF RawKnob0 < 0.0 THEN RawKnob0 := 0.0; END_IF;
			IF RawKnob0 > KNOB_SIM_MAX THEN RawKnob0 := KNOB_SIM_MAX; END_IF;

			// straight proportion
			RequestedConveyorVel := HMI_ReqConveyorVel;
			IF RequestedConveyorVel > MaxConveyorVel THEN RequestedConveyorVel := MaxConveyorVel; END_IF;
			IF RequestedConveyorVel < 0.0 THEN RequestedConveyorVel := 0.0; END_IF;
			HMI_ReqConveyorVel := RequestedConveyorVel;

		END_IF;

	ELSE
		// ===== REAL HARDWARE (B&R basetta) =====
		// buttons/LEDs come from IoMap.iom. DIs land on RAW vars (HW_DIx_Raw) and I copy
		// them to the buttons here, so no variable gets written by both the I/O image and
		// the code (in sim that would stomp the power latch). wiring:
		//   DI1 -> BtnPower   (rotary, maintained / level)
		//   DI2 -> BtnStop    (rotary, emergency)
		//   DI3 -> BtnStart   (push) + LedRun     (DO3)
		//   DI4 -> spare             + LedRunning (DO4)
		//   DI5 -> ConfirmBtn (trigger)
		//   DI6 -> BtnError   (reset) + LedError  (DO6)
		// P1 (HW_P1_Raw, INT 0..32767) = conveyor speed,  P2 (HW_P2_Raw) = knife speed
		BtnPower   := HW_DI1_Raw;   // maintained rotary = level power
		BtnStop    := HW_DI2_Raw;   // maintained rotary = emergency
		BtnStart   := HW_DI3_Raw;
		ConfirmBtn := HW_DI5_Raw;
		BtnError   := HW_DI6_Raw;

		// the basetta only has two pots (P1 conveyor, P2 knife) - no third one for the
		// ceiling - so I just hardcode it. lets P1 scale 0..MaxConveyorVel and keeps
		// SystemOK happy (needs MaxConveyorVel > 0). In sim this branch never runs
		// (knob 1 does the job), so no need to strip it out for simulation.
		MaxConveyorVel := 573.24;   // <-- pick whatever, keep it <= MaxConveyorCeiling

		// pots are noisy - run them through a simple low-pass (EMA) or the speed jitters.
		// TODO double-check the AI module is really 0..32767 (some are 0..65535 or signed)
		// before trusting the /32767 below.
		P1Filt := P1Filt + (INT_TO_REAL(HW_P1_Raw) - P1Filt) * AnalogFilterK;
		P2Filt := P2Filt + (INT_TO_REAL(HW_P2_Raw) - P2Filt) * AnalogFilterK;




		// P1 -> RequestedConveyorVel (0..MaxConveyorVel)
		IF KnobVelActive THEN
			// scale the filtered pot value
			TempConveyorVel := P1Filt * MaxConveyorVel / 32767.0;

			// deadband: only move if it changed by more than 0.5, otherwise it twitches
			IF ABS(TempConveyorVel - RequestedConveyorVel) > 0.5 THEN
				RequestedConveyorVel := TempConveyorVel;
			END_IF;

			// clamp
			IF RequestedConveyorVel < 0.0 THEN RequestedConveyorVel := 0.0; END_IF;
			IF RequestedConveyorVel > MaxConveyorVel THEN RequestedConveyorVel := MaxConveyorVel; END_IF;
		END_IF;

		// P2 -> RequestedKnifeVel (0..MaxKnifeVel), live like P1
		IF KnobVelActive THEN
			// scale
			TempKnifeVel := P2Filt * MaxKnifeVel / 32767.0;

			// deadband
			IF ABS(TempKnifeVel - RequestedKnifeVel) > 0.5 THEN
				RequestedKnifeVel := TempKnifeVel;
			END_IF;

			// clamp
			IF RequestedKnifeVel < 0.0 THEN RequestedKnifeVel := 0.0; END_IF;
			IF RequestedKnifeVel > MaxKnifeVel THEN RequestedKnifeVel := MaxKnifeVel; END_IF;
		END_IF;

		// push the real belt speed to the 7-seg display (AnalogOutput01 -> HW_7Seg)
		HW_7Seg := REAL_TO_INT(ConveyorActualVelocity);

	END_IF;

	// speed protection - runs for both modes
	IF VelProtectionMode THEN
		// saturate: just clamp quietly to the limit
		IF RequestedKnifeVel > MaxKnifeVel THEN
			KnifeVelocity := MaxKnifeVel;
		ELSE
			KnifeVelocity := RequestedKnifeVel;
		END_IF;
		IF RequestedConveyorVel > MaxConveyorVel THEN
			ConveyorVelocity := MaxConveyorVel;
		ELSE
			ConveyorVelocity := RequestedConveyorVel;
		END_IF;
	ELSE
		// strict: trip an error instead of clamping
		IF RequestedKnifeVel > MaxKnifeVel THEN
			KnifeError := TRUE;
		ELSE
			KnifeVelocity := RequestedKnifeVel;
		END_IF;
		IF RequestedConveyorVel > MaxConveyorVel THEN
			ConveyorError := TRUE;
		ELSE
			ConveyorVelocity := RequestedConveyorVel;
		END_IF;
	END_IF;

	// final belt-and-braces clamp on the knife
	IF KnifeVelocity < 0.0 THEN KnifeVelocity := 0.0; END_IF;
	IF KnifeVelocity > MaxKnifeVel THEN KnifeVelocity := MaxKnifeVel; END_IF;

END_PROGRAM
