PROGRAM _CYCLIC

	// blink generator - leave it running, I just read .Led when I need it
	BlinkSys(EnableBlink := TRUE);

	// edges (this cycle TRUE, last cycle FALSE)
	PowerEdge     := BtnPower   AND NOT PowerPrev;     // power button just pressed
	PowerFallEdge := NOT BtnPower AND PowerPrev;       // ...and just released
	StopEdge     := BtnStop    AND NOT StopPrev;
	StopFallEdge := NOT BtnStop AND StopPrev;
	ErrorEdge    := BtnError   AND NOT ErrorPrev;
	ProductEdge := ConfirmBtn AND NOT ProductPrev;
	StartEdge   := BtnStart   AND NOT StartPrev;

	// remember this cycle's values for next time
	PowerPrev   := BtnPower;
	StopPrev    := BtnStop;
	ErrorPrev   := BtnError;
	ProductPrev := ConfirmBtn;
	StartPrev   := BtnStart;

	// trigger handling.
	// if we're waiting or cutting -> just remember the press, deal with it back in WAIT_PRODUCT.
	// if we're mid decel/accel -> not allowed, throw the machine into MACHINE_ERROR
	// (DI6 red blink). only way out is the red reset or power cycle.
	IF MachinePowered AND ProductEdge AND NOT MachinePaused THEN
		IF State = CONVEYOR_STOPPING OR State = RESUME THEN
			MachineError := TRUE;
			State        := MACHINE_ERROR;
		ELSIF State = WAIT_PRODUCT OR State = CUTTING THEN
			ProductPending := TRUE;
		END_IF;
	END_IF;

	// is the machine good to go?
	// careful: ConveyorVelocity is set live by knob 0, so it's still 0 at CHECK_SYSTEM -
	// don't test it here or you can never start. what we actually need is that a
	// speed ceiling exists (MaxConveyorVel > 0), otherwise the request gets clamped to 0
	// and the belt never moves.
	SystemOK :=
	NOT ConveyorError AND
	NOT KnifeError    AND
	KnifeVelocity  > 0.0 AND
	MaxConveyorVel > 0.0;

	// power is a maintained signal, not a pulse:
	//   real hw  -> rotary switch DI1 holds it
	//   sim      -> yellow button, latched into maintained over in SIM_INPUT
	// pressed  -> power on, go home (POWERON_HOME)
	// released -> power off, wipe everything
	IF PowerEdge THEN
		// --- power ON ---
		MachinePowered := TRUE;
		MachinePaused  := FALSE;
		ProductPending := FALSE;
		StartPausePending := FALSE;
		MachineError   := FALSE;

		State              := POWERON_HOME;
		InitializeConveyor := TRUE;
		InitializeKnife    := TRUE;
		ConveyorEnable     := FALSE;
		KnifeEnable        := FALSE;
		ConveyorStopReq    := FALSE;
		KnifeDone          := FALSE;
		MaxConveyorLocked  := FALSE;
		KnobVelActive      := FALSE;
		KnobMaxActive      := FALSE;

	ELSIF PowerFallEdge THEN
		// --- power OFF --- treat it like flipping the master switch, reset the lot
		MachinePowered := FALSE;
		MachinePaused  := FALSE;
		ProductPending := FALSE;
		StartPausePending := FALSE;
		MachineError   := FALSE;

		State              := WAIT_START;
		InitializeConveyor := FALSE;
		InitializeKnife    := FALSE;
		ConveyorEnable     := FALSE;
		KnifeEnable        := FALSE;
		ConveyorStopReq    := FALSE;
		KnifeDone          := FALSE;
		MaxConveyorLocked  := FALSE;
		KnobVelActive      := FALSE;
		KnobMaxActive      := FALSE;
		ForceRehome        := FALSE;
		AutoInitCount      := 0;

		// dump all the speeds back to 0 too
		MaxConveyorVel       := 0.0;
		RequestedConveyorVel := 0.0;
		ConveyorVelocity     := 0.0;
		RequestedKnifeVel    := 0.0;
		KnifeVelocity        := 0.0;

	END_IF;

	// big STOP toggle - kills everything, comes back up in AUTO_INIT once released
	IF BtnStop AND MachinePowered AND
		(State = WAIT_PRODUCT    OR
		State = CONVEYOR_STOPPING OR
		State = CUTTING          OR
		State = RESUME           OR
		State = INIT) THEN

		State         := STOPPED;
		MachinePaused := FALSE;
		ProductPending := FALSE;
		StartPausePending := FALSE;
		// make sure nothing's left hanging
		ConveyorEnable     := FALSE;
		KnifeEnable        := FALSE;
		ConveyorStopReq    := FALSE;
		InitializeConveyor := FALSE;
		InitializeKnife    := FALSE;

	END_IF;

	// ===== main state machine =====
	IF MachinePowered THEN

		// green button = pause/resume.
		// only takes effect right away in WAIT_PRODUCT (belt free-running).
		// if we're in the middle of a cut (stopping/cutting/resume) I don't want to
		// interrupt the blade - just stash the request and apply it once we're back
		// in WAIT_PRODUCT (cut done -> stop the belt).
		IF StartEdge THEN
			IF State = WAIT_PRODUCT OR State = CONVEYOR_STOPPING OR State = RESUME THEN
				// free-run / decel / accel -> stop now (feed-hold).
				// on resume the belt finishes the missing bit up to the same cut point
				// (or back to running speed), ramp recomputed on what's left - see CONVEYOR.
				MachinePaused     := NOT MachinePaused;
				StartPausePending := FALSE;
			ELSIF State = CUTTING THEN
				// don't touch the blade mid-cut - just remember the toggle for later
				StartPausePending := NOT StartPausePending;
			END_IF;
		END_IF;

		CASE State OF

			// homing runs on every power-on (knife physically goes back home), then WAIT_START
			POWERON_HOME:
				ConveyorEnable := FALSE;
				KnifeEnable    := FALSE;
				KnobVelActive  := FALSE;

				IF NOT InitializeConveyor AND NOT InitializeKnife THEN
					State := WAIT_START;
				END_IF;

				// sitting here until someone hits start
			WAIT_START:
				ConveyorEnable     := FALSE;
				KnifeEnable        := FALSE;
				InitializeConveyor := FALSE;
				InitializeKnife    := FALSE;
				MaxConveyorLocked  := FALSE;
				KnobVelActive      := TRUE;   // knob 0 live now

				IF StartEdge THEN
					State := CHECK_SYSTEM;
				END_IF;

				// let the operator dial in the speeds, then check everything's ok
			CHECK_SYSTEM:
				KnobMaxActive  := TRUE;   // knob 1 -> MaxConveyorVel
				KnobVelActive  := TRUE;   // knob 0 -> ConveyorVelocity

				IF StartEdge AND SystemOK THEN
					// freeze knob 1, lock in the ceiling
					KnobMaxActive     := FALSE;
					MaxConveyorLocked := TRUE;

					InitializeConveyor := TRUE;
					InitializeKnife    := TRUE;

					State := INIT;
				END_IF;

				// wait for both axes to finish homing
			INIT:
				KnobVelActive  := TRUE;
				ConveyorEnable := FALSE;
				KnifeEnable    := FALSE;

				// both tasks report done
				IF NOT InitializeConveyor AND NOT InitializeKnife THEN
					ConveyorEnable := TRUE;
					State          := WAIT_PRODUCT;
				END_IF;

				// belt running, waiting for a product trigger
			WAIT_PRODUCT:
				ConveyorEnable := TRUE;
				KnifeEnable    := FALSE;
				KnobVelActive  := TRUE;

				IF ProductPending AND NOT MachinePaused THEN
					// got one - clear the latch and start positioning to the cut
					ProductPending := FALSE;

					ConveyorEnable  := TRUE;
					ConveyorStopReq := TRUE;

					State := CONVEYOR_STOPPING;
				END_IF;

				// belt creeps the product forward then stops under the blade
			CONVEYOR_STOPPING:
				ConveyorEnable := TRUE;
				KnifeEnable    := FALSE;

				IF ConveyorStopped THEN
					ConveyorStopReq := FALSE;
					KnifeEnable     := TRUE;
					State           := CUTTING;
				END_IF;

				// blade does its thing
			CUTTING:
				ConveyorEnable := FALSE;
				KnifeEnable    := TRUE;

				IF KnifeDone THEN
					KnifeEnable    := FALSE;
					IF StartPausePending THEN
						// someone asked for pause mid-cut: stop the belt right here at end
						// of cut, before it re-accelerates (no resume speed).
						StartPausePending := FALSE;
						MachinePaused     := TRUE;
						State             := WAIT_PRODUCT;
					ELSE
						ConveyorEnable := TRUE;
						State          := RESUME;
					END_IF;
				END_IF;

				// belt speeds back up
			RESUME:
				ConveyorEnable := TRUE;
				KnifeEnable    := FALSE;

				// hitting start here pauses immediately (via MachinePaused); the belt
				// just finishes its ramp on resume.
				IF ConveyorReady THEN
					State := WAIT_PRODUCT;
				END_IF;

				// dead stop. leaves only when BtnStop goes back OFF. note: we keep motor power on.
			STOPPED:
				ConveyorEnable     := FALSE;
				KnifeEnable        := FALSE;
				ConveyorStopReq    := FALSE;
				KnobVelActive      := FALSE;
				KnobMaxActive      := FALSE;

				IF ErrorEdge AND NOT BtnStop THEN
					// clear the errors (motors still powered, stop already released)
					ConveyorError      := FALSE;
					KnifeError         := FALSE;
					InitializeConveyor := FALSE;
					InitializeKnife    := FALSE;

					// unless we're told to keep them, wipe the speeds too
					IF NOT RetainVelocityOnReset THEN
						MaxConveyorVel       := 0.0;
						KnifeVelocity        := 0.0;
						RequestedKnifeVel    := 0.0;
						RequestedConveyorVel := 0.0;
						MaxConveyorLocked    := FALSE;
					END_IF;

					State := AUTO_INIT;
				END_IF;

				// auto re-home after a stop.
				// ForceRehome shoves the axes back without cutting power.
				// give it 3 cycles (~30ms) before kicking off the homing.
			AUTO_INIT:
				ConveyorEnable := FALSE;
				KnifeEnable    := FALSE;
				ForceRehome    := TRUE;
				AutoInitCount  := AutoInitCount + 1;
				// knife's return-home on reset lives in KN_RESET_HOME (ForceRehome);
				// at power-on homing the knife always does HomeMoveBackward anyway.

				IF AutoInitCount >= 3 AND NOT BtnStop THEN
					ForceRehome   := FALSE;
					AutoInitCount := 0;

					// both axes go back to start (knife backwards, belt home in place)
					InitializeConveyor := TRUE;
					InitializeKnife    := TRUE;
					State              := RESET_HOMING;
				END_IF;

				// wait for the homing to finish, then back to WAIT_START
				// (speeds were already cleared on the reset)
			RESET_HOMING:
				ConveyorEnable := FALSE;
				KnifeEnable    := FALSE;

				IF NOT InitializeConveyor AND NOT InitializeKnife THEN
					State := WAIT_START;
				END_IF;

				// trigger got pressed during decel/accel = operator error.
				// axes are halted (MachineError forces it in CONVEYOR/KNIFE), DI6 blinks red.
				// only escape is the red reset (-> rehome) or the power button.
			MACHINE_ERROR:
				ConveyorEnable := FALSE;
				KnifeEnable    := FALSE;
				ConveyorStopReq := FALSE;
				KnobVelActive  := FALSE;
				KnobMaxActive  := FALSE;

				IF ErrorEdge AND NOT BtnStop THEN
					MachineError       := FALSE;
					ConveyorError      := FALSE;
					KnifeError         := FALSE;
					InitializeConveyor := FALSE;
					InitializeKnife    := FALSE;

					IF NOT RetainVelocityOnReset THEN
						MaxConveyorVel       := 0.0;
						KnifeVelocity        := 0.0;
						RequestedKnifeVel    := 0.0;
						RequestedConveyorVel := 0.0;
						MaxConveyorLocked    := FALSE;
					END_IF;

					State := AUTO_INIT;   // rehome, then WAIT_START
				END_IF;

		END_CASE;

	END_IF;

	// LEDs - per the assignment spec:
	//   DI3 LedRun     -> green blink = ready/init/homing, solid green = running
	//   DI4 LedRunning -> solid red = moving (blinks when paused)
	//   DI6 LedError   -> red blink = error/stopped
	CASE State OF

		WAIT_START:
			LedProduct := FALSE;
			LedRun     := FALSE;
			LedRunning := FALSE;
			LedError   := FALSE;

		CHECK_SYSTEM:
			LedProduct := FALSE;
			LedRun     := BlinkSys.Led;
			LedRunning := FALSE;
			LedError   := FALSE;
		INIT:
			LedProduct := FALSE;
			LedRun     := BlinkSys.Led;
			LedRunning := FALSE;
			LedError   := FALSE;
		AUTO_INIT:
			LedProduct := FALSE;
			LedRun     := BlinkSys.Led;
			LedRunning := FALSE;
			LedError   := FALSE;
		RESET_HOMING:
			LedProduct := FALSE;
			LedRun     := BlinkSys.Led;
			LedRunning := FALSE;
			LedError   := FALSE;
		POWERON_HOME:
			LedProduct := FALSE;
			LedRun     := BlinkSys.Led;   // green blink = ready/init/homing
			LedRunning := FALSE;
			LedError   := FALSE;
		WAIT_PRODUCT:
			LedProduct := FALSE;
			LedRun     := TRUE;
			LedRunning := TRUE;
			LedError   := FALSE;
		CONVEYOR_STOPPING:
			LedProduct := BlinkSys.Led;		// DI5 blinks while the cutter's working
			LedRun     := FALSE;
			LedRunning := FALSE;
			LedError   := FALSE;
		CUTTING:
			LedProduct := BlinkSys.Led;		// DI5 blinks while the cutter's working
			LedRun     := FALSE;
			LedRunning := FALSE;
			LedError   := FALSE;
		RESUME:
			LedProduct := BlinkSys.Led;		// DI5 blinks while the cutter's working
			LedRun     := TRUE;            // solid green = running
			LedRunning := TRUE;            // solid red = moving
			LedError   := FALSE;

		STOPPED:
			LedProduct := FALSE;
			LedRun     := FALSE;
			LedRunning := FALSE;
			LedError   := BlinkSys.Led;
		MACHINE_ERROR:
			LedProduct := FALSE;
			LedRun     := FALSE;
			LedRunning := FALSE;
			LedError   := BlinkSys.Led;   // red blink = error/stopped

	END_CASE;

	// when paused, blink DI4 instead of holding it solid red so you can tell it's a feed-hold
	IF MachinePaused THEN
		LedRunning := BlinkSys.Led;
	END_IF;

END_PROGRAM
