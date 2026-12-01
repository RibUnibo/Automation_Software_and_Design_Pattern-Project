
FUNCTION_BLOCK MyGenericAxis (*TODO: Add your comment here*) (*$GROUP=User,$CAT=User,$GROUPICON=User.png,$CATICON=User.png*)
	VAR_INPUT
		AxisEnableGeneral : BOOL;
		MotionCmdGlobal : MotionCmd := CMD_STOP;
		AxisRef : UDINT;
		TargetPos : REAL;
		TargetVel : REAL;
		Acc : REAL;
		Dec : REAL;
		PulleyDiameter : REAL;
		GearRatio : REAL;
		HomeMoveBackward : BOOL := FALSE;
		HomingVel : REAL := 30.0;
		HomeKeepPos : BOOL := FALSE;
	END_VAR
	VAR_OUTPUT
		ActualPosDeg : REAL;
		ActualPosM : REAL;
		ActualVelM : REAL;
		MotionDone : BOOL;
		Status : WORD;
		ActualPos : REAL;
		ActualVel : REAL;
		Error : BOOL;
		ErrorID : UINT;
	END_VAR
	VAR
		Step : AXIS_STEP := STEP_CHECK_CMD;
		PrevCmd : MotionCmd := CMD_STOP;
		fbPower : MC_Power;
		fbHome : MC_Home;
		fbStop : MC_Stop;
		fbMoveVel : MC_MoveVelocity;
		fbMoveAbs : MC_MoveAbsolute;
		fbMoveAdd : MC_MoveAdditive;
		fbReadPos : MC_ReadActualPosition;
		fbReadVel : MC_ReadActualVelocity;
		fbReadError : MC_ReadAxisError;
		fbReadStatus : MC_ReadStatus;
		fbReset : MC_Reset;
		HomeDone : BOOL := FALSE;
		OldTargetVel : REAL;
		OldTargetPos : REAL;
	END_VAR
END_FUNCTION_BLOCK
