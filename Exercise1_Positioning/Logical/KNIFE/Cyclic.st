PROGRAM _CYCLIC

	// cut position in motor degrees.
	// KnifeDistance is global so the cut depth can be changed live (same idea as CutDistance on the belt).
	IF KnifeDistance > 0.0 THEN
		KnifeDistanceM := KnifeDistance;  // pull in the live value
	END_IF;

	KnifePosDeg := (KnifeDistanceM * 360.0 * GearRatioKnife)
	/ (3.14159 * PulleyDiameterKnife);

	// no power -> kill the axis, nothing else matters
	IF NOT MachinePowered THEN
		AxisCmd  := CMD_POWEROFF;
		KnifeDone := FALSE;

		IF AxisKnife.MotionDone THEN
			State := KN_IDLE;
		END_IF;

		// ----- normal operation -----
	ELSE

		// reset asked for a rehome -> go to KN_RESET_HOME.
		// keep the drive on so the axis stays referenced and we can drive back to 0
		// at HomingVel (you actually see it home, it's not a jump).
		IF ForceRehome THEN
			AxisEnable := TRUE;
			AxisCmd    := CMD_STOP;
			State      := KN_RESET_HOME;
		END_IF;

		// pause (green button): freeze the knife where it is,
		// resume carries on with the cut or the return from that point.
		IF MachinePaused THEN
			IF State = KN_FWD THEN
				KnifePrevState := KN_FWD;
				AxisCmd        := CMD_STOP;
				State          := KN_PAUSED;
			ELSIF State = KN_BWD THEN
				KnifePrevState := KN_BWD;
				AxisCmd        := CMD_STOP;
				State          := KN_PAUSED;
			END_IF;
		END_IF;

		CASE State OF

				// axis off, waiting for init
			KN_IDLE:
				AxisEnable := FALSE;
				AxisCmd    := CMD_STOP;
				KnifeDone  := FALSE;

				IF InitializeKnife THEN
					AxisEnable := TRUE;
					State      := KN_HOMING;
				END_IF;

				// powering up + homing
			KN_HOMING:
				IF AxisKnife.MotionDone THEN
					InitializeKnife := FALSE;
					State           := KN_READY;
				END_IF;

				// homed, waiting for MAIN to enable a cut
			KN_READY:
				AxisCmd   := CMD_STOP;

				// hold KnifeDone TRUE until MAIN drops KnifeEnable
				IF NOT KnifeEnable THEN
					KnifeDone := FALSE;
				END_IF;

				// same re-init trick as the belt: after Stop+Reset the drive stays ON so
				// we never hit KN_IDLE, we stay in KN_READY. Answer a new homing request
				// from here too, or InitializeKnife never clears and MAIN hangs in INIT.
				IF InitializeKnife THEN
					AxisEnable := TRUE;
					State      := KN_HOMING;
				ELSIF KnifeEnable AND NOT KnifeDone AND ConveyorStopped AND NOT MachinePaused
					AND KnifeVelocity > 0.0 THEN
					// fire the absolute move into the cut.
					// need KnifeVelocity > 0: knife speed is adjustable now, and a
					// MoveAbsolute at speed 0 would never finish, so the cut would never start.
					// ConveyorStopped makes sure the belt is actually standing still first.
					TargetPosi     := KnifePosDeg;
					TargetVelocity := KnifeVelocity;
					AxisCmd        := CMD_POSITION;
					State          := KN_FWD;
				END_IF;

				// driving down into the cut
			KN_FWD:
				AxisCmd := CMD_POSITION;

				IF AxisKnife.MotionDone THEN
					AxisCmd := CMD_STOP;
					State   := KN_WAIT_STOP;
				END_IF;

				// MAIN pulled the plug mid-cut -> bail
				IF NOT KnifeEnable THEN
					AxisCmd := CMD_STOP;
					State   := KN_READY;
				END_IF;

				// settle before heading back
			KN_WAIT_STOP:
				AxisCmd := CMD_STOP;

				IF AxisKnife.Step = STEP_IDLE AND NOT MachinePaused THEN
					// go home with a NEGATIVE additive move.
					// on a rotary axis an absolute-to-0 would take the long way round forward;
					// the negative additive guarantees we back out the exact distance instead.
					TargetPosi     := -KnifePosDeg;
					TargetVelocity := KnifeVelocity;
					AxisCmd        := CMD_ADD_MOVE;
					State          := KN_BWD;
				END_IF;

				// backing out to home
			KN_BWD:
				AxisCmd := CMD_ADD_MOVE;

				IF AxisKnife.MotionDone THEN
					AxisCmd := CMD_STOP;
					State   := KN_DONE;
				END_IF;

				// note: no abort here on purpose - even if MAIN disables, finish the
				// return home. for safety the blade must always end up back at 0.

				// cut + return finished
			KN_DONE:
				AxisCmd   := CMD_STOP;
				KnifeDone := TRUE;   // tell MAIN and the belt we're done

				// straight back to READY for the next one
				State := KN_READY;

				// paused (green button). knife stopped; resume continues the fwd or the return
			KN_PAUSED:
				AxisCmd   := CMD_STOP;
				KnifeDone := FALSE;

				IF NOT MachinePaused THEN
					IF KnifePrevState = KN_FWD THEN
						// carry on into the cut
						TargetPosi     := KnifePosDeg;
						TargetVelocity := KnifeVelocity;
						AxisCmd        := CMD_POSITION;
						State          := KN_FWD;
					ELSE
						// carry on home: additive of whatever's left (-actual pos -> back to 0)
						TargetPosi     := -AxisKnife.ActualPosDeg;
						TargetVelocity := KnifeVelocity;
						AxisCmd        := CMD_ADD_MOVE;
						State          := KN_BWD;
					END_IF;
				END_IF;

				// reset rehome: controlled return to 0 at HomingVel (drive ON / referenced, no jump)
			KN_RESET_HOME:
				AxisEnable := TRUE;
				AxisCmd    := CMD_STOP;

				IF InitializeKnife AND AxisKnife.Step = STEP_IDLE THEN
					IF ABS(AxisKnife.ActualPosDeg) > 0.5 THEN
						// not at 0 -> drive back there slowly
						TargetPosi     := -AxisKnife.ActualPosDeg;
						TargetVelocity := HomingVel;
						AxisCmd        := CMD_ADD_MOVE;
						State          := KN_RESET_WAIT;
					ELSE
						// already at 0 - skip the move (a zero-distance move would stall the reset)
						InitializeKnife := FALSE;
						State           := KN_READY;
					END_IF;
				END_IF;

			KN_RESET_WAIT:
				AxisEnable := TRUE;
				AxisCmd    := CMD_ADD_MOVE;

				IF AxisKnife.MotionDone THEN
					AxisCmd         := CMD_STOP;
					InitializeKnife := FALSE;
					State           := KN_READY;
				END_IF;

		END_CASE;

	END_IF;

	// emergency (mushroom or MachineError): brake the knife HARD, leave the normal params alone
	IF (BtnStop OR MachineError) AND MachinePowered THEN
		AxisCmd     := CMD_STOP;
		KnifeDecEff := EmergencyDec;
	ELSE
		KnifeDecEff := KnifeDec;
	END_IF;

	// hand it to the axis FB
	AxisKnife(
	AxisRef           := ADR(gAxis02),
	AxisEnableGeneral := AxisEnable,
	MotionCmdGlobal   := AxisCmd,
	TargetPos         := TargetPosi,
	TargetVel         := TargetVelocity,
	Acc               := KnifeAcc,
	Dec               := KnifeDecEff,
	PulleyDiameter    := PulleyDiameterKnife,
	GearRatio         := GearRatioKnife,
	// blade ALWAYS backs out to its mechanical home (0) during power-on homing:
	// if you cut the power mid-cut, next power-on it physically returns to the start
	// instead of just zeroing wherever it happens to be sitting.
	HomeMoveBackward  := TRUE,
	HomingVel         := HomingVel,
	HomeKeepPos       := FALSE
	);

	// read back pos/vel, clamp ACP10 garbage
	IF ABS(AxisKnife.ActualPosM) < 100000.0 THEN
		KnifeActualPosition := AxisKnife.ActualPosM;
	ELSE
		KnifeActualPosition := 0.0;
	END_IF;
	IF ABS(AxisKnife.ActualVelM) < 100000.0 THEN
		KnifeActualVelocity := AxisKnife.ActualVelM;
	ELSE
		KnifeActualVelocity := 0.0;
	END_IF;

	(* bucket the knife speed: normal / high / warning *)
	IF KnifeActualVelocity < 38.0 THEN
		Knife_normal_vel := TRUE;
		Knife_high_speed := FALSE;
		Knife_warning    := FALSE;
	ELSIF KnifeActualVelocity < 45.3 THEN          (* 38.0 .. 45.3 *)
		Knife_normal_vel := FALSE;
		Knife_high_speed := TRUE;
		Knife_warning    := FALSE;
	ELSE                                            (* >= 45.3 *)
		Knife_normal_vel := FALSE;
		Knife_high_speed := FALSE;
		Knife_warning    := TRUE;
	END_IF;

	// powered off -> blank the readouts
	IF NOT MachinePowered THEN
		KnifeActualPosition := 0.0;
		KnifeActualVelocity := 0.0;
	END_IF;

END_PROGRAM
