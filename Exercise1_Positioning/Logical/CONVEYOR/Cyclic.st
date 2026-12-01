PROGRAM _CYCLIC

	// photocell-to-blade distance, converted into motor degrees.
	// CutDistance lives in Global.var so it can be tweaked live.
	IF CutDistance > 0.0 THEN
		CutDistanceM := CutDistance;  // pull in the live value
	END_IF;

	TargetPosDeg := (CutDistanceM * 360.0 * GearRatio)
	/ (3.14159 * PulleyDiameter);

	// little stopping distance used when the green button holds the belt (pause).
	// way shorter than the real cut distance.
	PauseStopPosDeg := (PauseStopDistanceM * 360.0 * GearRatio)
	/ (3.14159 * PulleyDiameter);

	// no power -> everything else can wait, just kill the axis
	IF NOT MachinePowered THEN
		MotionCommand  := CMD_POWEROFF;
		ConveyorStopped := FALSE;
		ConveyorReady   := FALSE;

		IF ConveyorAxis.MotionDone THEN
			State := CV_IDLE;
		END_IF;

		// ----- normal operation -----
	ELSE

		// reset asked for a rehome -> drop into CV_RESET_HOME.
		// don't power off here: keep the drive on so the axis stays referenced and
		// we can drive it home at HomingVel (controlled, not a jump).
		IF ForceRehome THEN
			AxisEnable    := TRUE;
			MotionCommand := CMD_STOP;
			State         := CV_RESET_HOME;
		END_IF;

		// pause (green button): stop the belt but remember exactly where it was,
		// so resume picks up from the same spot.
		IF MachinePaused THEN
			IF State = CV_RUNNING OR State = CV_ACCELERATING OR State = CV_POSITIONING THEN

				IF State = CV_POSITIONING THEN
					PausePrevState := CV_POSITIONING;   // came from positioning -> resume positioning
				ELSE
					PausePrevState := CV_RUNNING;       // came from running -> resume in velocity
				END_IF;

				// stop within PauseStopDistanceM (much shorter than a cut).
				// Dec = v^2 / (2*d) off the CURRENT speed, so the stopping distance
				// stays the same short length no matter how fast we were going.
				IF PauseStopPosDeg > 0.1 AND ABS(ConveyorAxis.ActualVel) > 0.1 THEN
					ConveyorDec := (ConveyorAxis.ActualVel * ConveyorAxis.ActualVel)
					/ (2.0 * PauseStopPosDeg);
				ELSE
					ConveyorDec := 500.0;
				END_IF;
				IF ConveyorDec < 1.0     THEN ConveyorDec := 1.0;     END_IF;   // keep it sane
				IF ConveyorDec > 20000.0 THEN ConveyorDec := 20000.0; END_IF;

				MotionCommand := CMD_STOP;
				ConveyorReady := FALSE;
				State         := CV_PAUSED;
			END_IF;
		END_IF;

		CASE State OF

				// axis off, sitting here until MAIN asks for init
			CV_IDLE:
				AxisEnable      := FALSE;
				MotionCommand   := CMD_STOP;
				ConveyorStopped := FALSE;
				ConveyorReady   := FALSE;

				IF InitializeConveyor THEN
					AxisEnable := TRUE;
					State      := CV_HOMING;
				END_IF;

				// powering up + homing
			CV_HOMING:
				IF ConveyorAxis.MotionDone THEN
					// remember where home is for this power-on - reset brings us back here
					ConveyorHomePos    := ConveyorAxis.ActualPosDeg;
					InitializeConveyor := FALSE;
					State              := CV_READY;
				END_IF;

				// homed and waiting for the go-ahead
			CV_READY:
				MotionCommand   := CMD_STOP;
				ConveyorStopped := TRUE;
				ConveyorReady   := FALSE;

				// re-init trick: after a Stop+Reset the drive stays ON, so we never drop
				// to CV_IDLE - we land back here in CV_READY. So we have to answer a
				// fresh homing request from here too, otherwise InitializeConveyor never
				// clears and MAIN gets stuck in INIT forever.
				IF InitializeConveyor THEN
					AxisEnable := TRUE;
					State      := CV_HOMING;
				ELSIF ConveyorEnable AND ConveyorVelocity > 0.0 AND NOT MachinePaused THEN
					State := CV_PRE_RUN;
				END_IF;

			CV_PRE_RUN:
				IF ConveyorAxis.Step = STEP_IDLE THEN
					TargetVelocity := ConveyorVelocity;
					MotionCommand  := CMD_VELOCITY;
					State          := CV_RUNNING;
				END_IF;

			CV_RUNNING:
				ConveyorStopped := FALSE;
				ConveyorReady   := TRUE;

				// follow the knob live
				TargetVelocity := ConveyorVelocity;

				// knob went to zero -> stop nicely
				IF ConveyorVelocity <= 0.0 THEN
					MotionCommand := CMD_STOP;
					State         := CV_READY;
				END_IF;

				IF NOT ConveyorEnable THEN
					MotionCommand := CMD_STOP;
					State         := CV_READY;
				END_IF;

				// trigger came in -> start braking toward the cut point (CutDistanceM)
				IF ConveyorStopReq THEN
					// positioning the product under the blade (step 3 of the assignment).
					// product has to move forward a fixed distance (CutDistance) and stop dead.
					// braking from the kinematics:  Dec = v^2 / (2*d)
					//   v = current belt speed (deg/s),  d = cut distance TargetPosDeg (deg)
					// I capture an ABSOLUTE target now (current pos + d) and MC_MoveAbsolute to it,
					// so the stop point is fixed and the belt won't overshoot then crawl back.
					DecelInitVel    := TargetVelocity;                       // speed we start braking from
					CutTargetPosDeg := ConveyorAxis.ActualPosDeg + TargetPosDeg; // absolute cut point

					IF TargetPosDeg > 0.1 AND DecelInitVel > 0.1 THEN
						ConveyorDec := (DecelInitVel * DecelInitVel) / (2.0 * TargetPosDeg);
					ELSE
						ConveyorDec := ConveyorAcc;          // fallback if numbers are silly
					END_IF;
					// brake a touch harder than the formula so we land sharp, no overshoot
					ConveyorDec := ConveyorDec * DecelSafetyFactor;
					IF ConveyorDec < 1.0     THEN ConveyorDec := 1.0;     END_IF;
					IF ConveyorDec > 20000.0 THEN ConveyorDec := 20000.0; END_IF;

					TargetPosition := CutTargetPosDeg;       // where to stop
					TargetVelocity := DecelInitVel;          // hold v, then ramp down
					MotionCommand  := CMD_POSITION;          // MC_MoveAbsolute
					ConveyorReady  := FALSE;
					State          := CV_POSITIONING;
				END_IF;

				// braking down to the cut point
			CV_POSITIONING:
				// MoveAbsolute running toward CutTargetPosDeg: belt covers the cut distance
				// while decelerating and parks right under the blade.
				// don't slam CMD_STOP in here or you abort the move - leave it on CMD_POSITION.
				ConveyorStopped := FALSE;
				ConveyorReady   := FALSE;
				MotionCommand   := CMD_POSITION;

				// the ActualVel < 1.0 check stops us reacting to the stale MotionDone left
				// over from velocity mode - only call it stopped once we're really at v~0.
				IF ConveyorAxis.MotionDone AND (ABS(ConveyorAxis.ActualVel) < 1.0) THEN
					ConveyorStopped := TRUE;
					State           := CV_STOPPED;
				END_IF;

				// parked, waiting for the blade to finish
			CV_STOPPED:
				MotionCommand   := CMD_STOP;
				ConveyorStopped := TRUE;
				ConveyorReady   := FALSE;

				// MAIN drops ConveyorEnable once the cut's done -> move on to wait for resume
				IF NOT ConveyorEnable THEN
					State := CV_WAIT_RESUME;
				END_IF;

				// cut done, waiting to be re-enabled, then ramp back up
			CV_WAIT_RESUME:
				MotionCommand   := CMD_STOP;
				ConveyorStopped := TRUE;
				ConveyorReady   := FALSE;

				IF ConveyorEnable AND NOT MachinePaused THEN
					// accelerate back to nominal (ramp uses ConveyorAcc)
					TargetVelocity := ConveyorVelocity;
					ConveyorDec    := 30.0;
					MotionCommand  := CMD_VELOCITY;
					State          := CV_ACCELERATING;
				END_IF;

				// speeding back up after the cut - basically the reverse of CV_POSITIONING
			CV_ACCELERATING:
				// MoveVelocity ramping up to ConveyorVelocity at ConveyorAcc.
				// MotionDone flips TRUE once we hit InVelocity at the target (back to speed)

				ConveyorReady   := FALSE;
				MotionCommand   := CMD_VELOCITY;
				TargetVelocity  := ConveyorVelocity;

				IF ConveyorAxis.MotionDone THEN
					ConveyorStopped := FALSE;
					ConveyorReady   := TRUE;
					State           := CV_RUNNING;
				END_IF;

				// paused (green button). belt's stopped; resume continues from the exact spot
			CV_PAUSED:
				ConveyorStopped := FALSE;
				ConveyorReady   := FALSE;
				MotionCommand   := CMD_STOP;

				IF NOT MachinePaused THEN
					IF PausePrevState = CV_POSITIONING THEN
						// we were positioning - finish the trip to the SAME cut point.
						// less distance left now, so recompute a HARDER brake
						// (Dec = v^2 / (2*d_left)) to still land under the blade clean.
						DecRemainingDeg := CutTargetPosDeg - ConveyorAxis.ActualPosDeg;
						IF DecRemainingDeg > 0.1 AND DecelInitVel > 0.1 THEN
							ConveyorDec := (DecelInitVel * DecelInitVel)
							/ (2.0 * DecRemainingDeg);
							ConveyorDec := ConveyorDec * DecelSafetyFactor;
							IF ConveyorDec < 1.0     THEN ConveyorDec := 1.0;     END_IF;
							IF ConveyorDec > 20000.0 THEN ConveyorDec := 20000.0; END_IF;
						END_IF;

						TargetPosition := CutTargetPosDeg;   // same absolute target as before
						TargetVelocity := DecelInitVel;
						MotionCommand  := CMD_POSITION;       // MC_MoveAbsolute
						State          := CV_POSITIONING;
					ELSE
						// we were just running - ramp back to nominal speed
						TargetVelocity := ConveyorVelocity;
						ConveyorDec    := 30.0;
						MotionCommand  := CMD_VELOCITY;
						State          := CV_ACCELERATING;
					END_IF;
				END_IF;

				// reset rehome: drive back to the power-on home, controlled, at HomingVel
				// (drive stays ON / referenced so it's a real move, not a jump)
			CV_RESET_HOME:
				AxisEnable      := TRUE;
				MotionCommand   := CMD_STOP;
				ConveyorStopped := FALSE;
				ConveyorReady   := FALSE;

				IF InitializeConveyor AND ConveyorAxis.Step = STEP_IDLE THEN
					IF ABS(ConveyorAxis.ActualPosDeg - ConveyorHomePos) > 0.5 THEN
						TargetPosition := ConveyorHomePos;   // the home we saved at power-on
						TargetVelocity := HomingVel;         // slow and fixed
						ConveyorDec    := ConveyorAcc;
						MotionCommand  := CMD_POSITION;      // MC_MoveAbsolute
						State          := CV_RESET_WAIT;
					ELSE
						// basically already home -> nothing to move
						InitializeConveyor := FALSE;
						State              := CV_READY;
					END_IF;
				END_IF;

			CV_RESET_WAIT:
				AxisEnable      := TRUE;
				MotionCommand   := CMD_POSITION;
				ConveyorStopped := FALSE;
				ConveyorReady   := FALSE;

				IF ConveyorAxis.MotionDone THEN
					MotionCommand      := CMD_STOP;
					InitializeConveyor := FALSE;
					State              := CV_READY;
				END_IF;

		END_CASE;

	END_IF;

	// emergency (mushroom button or MachineError): brake HARD.
	// overrides everything - slam CMD_STOP with the big EmergencyDec, leave the
	// normal motion params alone.
	IF (BtnStop OR MachineError) AND MachinePowered THEN
		MotionCommand  := CMD_STOP;
		ConveyorReady  := FALSE;
		ConveyorDecEff := EmergencyDec;
	ELSE
		ConveyorDecEff := ConveyorDec;
	END_IF;

	// hand it all to the axis FB
	ConveyorAxis(
	AxisRef          := ADR(gAxis01),
	AxisEnableGeneral := AxisEnable,
	MotionCmdGlobal  := MotionCommand,
	TargetVel        := TargetVelocity,
	TargetPos        := TargetPosition,
	Acc              := ConveyorAcc,
	Dec              := ConveyorDecEff,
	PulleyDiameter   := PulleyDiameter,
	GearRatio        := GearRatio,
	HomeMoveBackward := FALSE,
	HomingVel        := HomingVel,
	HomeKeepPos      := TRUE
	);

	// read back actual pos/vel. ACP10 occasionally spits out garbage, so sanity-clamp it
	IF ABS(ConveyorAxis.ActualPosM) < 100000.0 THEN
		ConveyorActualPosition := ConveyorAxis.ActualPosM;
	ELSE
		ConveyorActualPosition := 0.0;
	END_IF;
	IF ABS(ConveyorAxis.ActualVelM) < 100000.0 THEN
		ConveyorActualVelocity := ConveyorAxis.ActualVelM;
	ELSE
		ConveyorActualVelocity := 0.0;
	END_IF;

	// bucket the belt speed: normal / high / warning (for the HMI lamps)
	IF ConveyorActualVelocity < 74.0 THEN
		Conv_normal_vel := TRUE;
		Conv_high_speed := FALSE;
		Conv_warning    := FALSE;
	ELSIF ConveyorActualVelocity < 90.0 THEN
		Conv_normal_vel := FALSE;
		Conv_high_speed := TRUE;
		Conv_warning    := FALSE;
	ELSE
		Conv_normal_vel := FALSE;
		Conv_high_speed := FALSE;
		Conv_warning    := TRUE;
	END_IF;

	// odometer - only count forward movement
	DeltaPosM := ConveyorAxis.ActualPosM - PrevPosM;
	IF DeltaPosM > 0.0 THEN
		TotalDistanceM := TotalDistanceM + DeltaPosM;
	END_IF;
	PrevPosM := ConveyorAxis.ActualPosM;

	// totals for the visu
	TotalDistanceCm  := TotalDistanceM/100;		// m -> cm
	TotalRevolutions := (TotalDistanceM * GearRatio) / (3.14159 * PulleyDiameter);

	// powered off -> blank the pos/vel/odometer readouts
	IF NOT MachinePowered THEN
		ConveyorActualPosition := 0.0;
		ConveyorActualVelocity := 0.0;
		TotalDistanceM   := 0.0;
		TotalDistanceCm  := 0.0;
		TotalRevolutions := 0.0;
		PrevPosM         := ConveyorAxis.ActualPosM;
	END_IF;

END_PROGRAM
