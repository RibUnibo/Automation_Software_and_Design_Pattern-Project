FUNCTION_BLOCK BlinkSystem
	SystemClock := NOT SystemClock;
	//==================================================
	// CLOCK GENERATION (100 ms)
	//==================================================
	IF SystemClock AND NOT SystemClockOld THEN
		Timer100ms := Timer100ms - 1;
	END_IF;

	SystemClockOld := SystemClock;

	Clock100ms := (Timer100ms = 0);

	IF Clock100ms THEN
		Timer100ms := 10;
	END_IF;


	//==================================================
	// BLINK LOGIC
	//==================================================
	IF EnableBlink THEN
		IF (Clock100ms AND NOT ClockOld) THEN
			Led := NOT Led;
		END_IF;
	ELSE
		Led := FALSE;
	END_IF;

	ClockOld := Clock100ms;
		
END_FUNCTION_BLOCK