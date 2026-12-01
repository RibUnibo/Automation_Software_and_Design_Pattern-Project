
FUNCTION_BLOCK BlinkSystem
	VAR_INPUT
		EnableBlink : BOOL := FALSE;
	END_VAR
	VAR_OUTPUT
		Clock100ms : BOOL;
		Led : BOOL;
	END_VAR
	VAR
		ClockOld : BOOL := FALSE;
		SystemClock : BOOL := TRUE;
		SystemClockOld : BOOL := FALSE;
		Timer100ms : INT := 50;
	END_VAR
END_FUNCTION_BLOCK
