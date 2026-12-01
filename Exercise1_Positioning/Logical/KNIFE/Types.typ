
TYPE
	KNIFE_STATE : 
		(
		KN_IDLE := 0,
		KN_HOMING := 1,
		KN_WAIT_READY := 2,
		KN_READY := 3,
		KN_FWD := 4,
		KN_WAIT_STOP := 5,
		KN_WAIT_IDLE := 9,
		KN_BWD := 6,
		KN_DONE := 7,
		KN_PAUSED := 8,
		KN_RESET_HOME := 10,
		KN_RESET_WAIT := 11
		);
END_TYPE
