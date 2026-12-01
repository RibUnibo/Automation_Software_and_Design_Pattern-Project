FUNCTION_BLOCK MyGenericAxis

	IF MotionCmdGlobal = CMD_POWEROFF THEN 
		Step := STEP_POWEROFF;
	END_IF;

	//--------------------------------------------------
	// FSM
	//--------------------------------------------------
	CASE Step OF

		STEP_CHECK_CMD:
			MotionDone := FALSE;

			IF AxisEnableGeneral THEN
				fbPower.Enable := TRUE;
				Step := STEP_WAIT_POWER;
			END_IF;

		STEP_WAIT_POWER:
			IF fbPower.Status AND NOT HomeDone THEN
				// Ritorno a 0 con movimento additivo SOLO se richiesto E se la
				// posizione attuale e' valida/limitata (evita corse infinite con
				// valori garbage dell'encoder -> niente blocco del sistema).
				IF HomeMoveBackward AND (ABS(ActualPos) > 0.5) AND (ABS(ActualPos) < 720.0) THEN
					// asse rotativo (coltello): torna a 0 ANDANDO INDIETRO
					// con un movimento additivo negativo (mai il "giro lungo").
					// Guard > 0.5: se e' gia' a home niente movimento di distanza
					// nulla (che resterebbe appeso), si referenzia in loco.
					fbMoveAdd.Execute := TRUE;
					Step := STEP_PRE_HOME;
				ELSE
					// home sul posto: la posizione attuale diventa lo zero
					// (nessuno spostamento). Usato a power-on e per il nastro.
					fbHome.Execute := TRUE;
					Step := STEP_HOMING;
				END_IF;
			END_IF;

			// errore durante power on
			IF fbPower.Error THEN
				fbPower.Enable := FALSE;
				Step := STEP_CHECK_CMD;
			END_IF;

		STEP_PRE_HOME:
			// ritorno a 0 all'indietro (additivo) prima di azzerare il riferimento
			IF fbMoveAdd.Done THEN
				fbMoveAdd.Execute := FALSE;
				fbHome.Execute    := TRUE;
				Step              := STEP_HOMING;
			END_IF;

			// Se il pre-home move fallisce, salta direttamente all'homing
			// in posizione attuale (evita il loop STEP_CHECK_CMD -> STEP_WAIT_POWER)
			IF fbMoveAdd.Error THEN
				fbMoveAdd.Execute := FALSE;
				fbHome.Execute    := TRUE;
				Step              := STEP_HOMING;
			END_IF;

		STEP_HOMING:
			IF fbHome.Done THEN
				fbHome.Execute := FALSE;
				HomeDone := TRUE;
				MotionDone := TRUE;
				Step := STEP_IDLE;
			END_IF;

			// errore durante homing
			IF fbHome.Error THEN
				fbHome.Execute := FALSE;
				HomeDone := FALSE;
				Step := STEP_CHECK_CMD;
			END_IF;

		STEP_IDLE:
			IF NOT AxisEnableGeneral THEN
				fbPower.Enable := FALSE;
				HomeDone := FALSE;
				Step := STEP_CHECK_CMD;
			END_IF;

			IF MotionCmdGlobal <> PrevCmd THEN
				PrevCmd := MotionCmdGlobal;
				MotionDone := FALSE;

				CASE MotionCmdGlobal OF

					CMD_VELOCITY:
						fbMoveVel.Execute := TRUE;
						OldTargetVel := TargetVel;
						Step := STEP_RUN_VELOCITY;

					CMD_POSITION:
						fbMoveAbs.Execute := TRUE;
						OldTargetPos := TargetPos; // <-- AGGIUNTA
						Step := STEP_RUN_POSITION;

					CMD_ADD_MOVE:
						fbMoveAdd.Execute := TRUE;
						Step := STEP_RUN_ADDITIVE;

					CMD_STOP:
						fbStop.Execute := TRUE;
						Step := STEP_STOPPING;

				END_CASE;

			END_IF;

		STEP_RUN_VELOCITY:
			IF TargetVel <> OldTargetVel THEN
				// Se la velocità è cambiata, abbasso il comando (preparo il salto)
				fbMoveVel.Execute := FALSE;
				OldTargetVel := TargetVel;
			ELSIF NOT fbMoveVel.Execute THEN
				// Al ciclo di clock successivo rialzo a TRUE (Fronte di salita!)
				fbMoveVel.Execute := TRUE;
			END_IF;

			IF fbMoveVel.InVelocity THEN
				MotionDone := TRUE;
			END_IF;

			IF fbMoveVel.Error THEN
				fbMoveVel.Execute := FALSE;
				MotionDone := FALSE;
				Step := STEP_ERROR;
			END_IF;

			IF MotionCmdGlobal <> CMD_VELOCITY THEN
				fbMoveVel.Execute := FALSE;
				Step := STEP_IDLE;
			END_IF;

		STEP_RUN_POSITION:
			
			// ----------------------------------------------------
			// RE-TRIGGER LOGIC: Cambio posizione in tempo reale
			// ----------------------------------------------------
			IF TargetPos <> OldTargetPos THEN
				fbMoveAbs.Execute := FALSE;
				OldTargetPos := TargetPos;
			ELSIF NOT fbMoveAbs.Execute THEN
				fbMoveAbs.Execute := TRUE;
			END_IF;
			
			IF fbMoveAbs.Done THEN
				fbMoveAbs.Execute := FALSE;
				MotionDone := TRUE;
				Step := STEP_IDLE;
			END_IF;

			IF fbMoveAbs.Error THEN
				fbMoveAbs.Execute := FALSE;
				MotionDone := FALSE;
				Step := STEP_ERROR;
			END_IF;

			IF MotionCmdGlobal <> CMD_POSITION THEN
				fbMoveAbs.Execute := FALSE;
				Step := STEP_IDLE;
			END_IF;

		STEP_RUN_ADDITIVE:
			IF fbMoveAdd.Done THEN
				fbMoveAdd.Execute := FALSE;
				MotionDone := TRUE;
				Step := STEP_IDLE;
			END_IF;

			IF fbMoveAdd.Error THEN
				fbMoveAdd.Execute := FALSE;
				MotionDone := FALSE;
				Step := STEP_ERROR;
			END_IF;

			IF MotionCmdGlobal <> CMD_ADD_MOVE THEN
				fbMoveAdd.Execute := FALSE;
				Step := STEP_IDLE;
			END_IF;

		STEP_STOPPING:
			IF fbStop.Done THEN
				fbMoveVel.Execute := FALSE;
				fbMoveAbs.Execute := FALSE;
				fbMoveAdd.Execute := FALSE;
				fbStop.Execute    := FALSE;
				MotionDone        := TRUE;
				Step              := STEP_IDLE;
			END_IF;

			IF fbStop.Error THEN
				fbStop.Execute := FALSE;
				Step           := STEP_IDLE;
			END_IF;

		STEP_POWEROFF:
			//------------------------------------------
			// ferma tutti i FB di movimento
			//------------------------------------------
			fbMoveVel.Execute := FALSE;
			fbMoveAbs.Execute := FALSE;
			fbMoveAdd.Execute := FALSE;
			fbStop.Execute    := FALSE;
			//------------------------------------------
			// disabilita potenza
			//------------------------------------------
			fbPower.Enable := FALSE;
			//------------------------------------------
			// reset stati interni
			//------------------------------------------
			HomeDone   := FALSE;
			MotionDone := FALSE;
			PrevCmd    := CMD_POWEROFF; // NON settare CMD_STOP qui
			//------------------------------------------
			// aspetta che fbPower sia davvero disabilitato
			//------------------------------------------
			IF NOT fbPower.Status THEN
				MotionDone := TRUE;
				Step       := STEP_CHECK_CMD;
			END_IF;

			//------------------------------------------
			// STEP_ERROR - recupero errore di movimento
			// MC_Reset cancella l'errore, poi PrevCmd := CMD_RESET forza
			// il re-dispatch del comando attuale (es. la velocita' riparte
			// dopo una pausa). Cosi' l'asse non resta MAI bloccato.
			//------------------------------------------
		STEP_ERROR:
			fbReset.Execute := TRUE;
			IF fbReset.Done OR fbReset.Error THEN
				fbReset.Execute := FALSE;
				MotionDone      := FALSE;
				PrevCmd         := CMD_RESET;   // forza re-dispatch al prossimo ciclo
				Step            := STEP_IDLE;
			END_IF;

	END_CASE;

	//--------------------------------------------------
	// FB CALLS
	//--------------------------------------------------
	fbPower.Axis := AxisRef;
	fbPower();

	fbReset.Axis := AxisRef;
	fbReset();

	fbHome.Axis     := AxisRef;
	// HomeKeepPos (nastro endless): referenzia alla posizione ATTUALE -> nessun
	// salto della posizione (il nastro non "torna indietro" di colpo).
	// Altrimenti (coltello) azzera a 0.
	IF HomeKeepPos AND (ABS(ActualPos) < 1.0E6) THEN
		fbHome.Position := ActualPos;
	ELSE
		fbHome.Position := 0.0;
	END_IF;
	fbHome();

	fbStop.Axis         := AxisRef;
	fbStop.Deceleration := Dec;		// per la rampa di decelerazione
	fbStop();

	fbMoveVel.Axis         := AxisRef;
	fbMoveVel.Velocity     := TargetVel;
	fbMoveVel.Acceleration := Acc;
	fbMoveVel.Deceleration := Dec;
	fbMoveVel();

	fbMoveAbs.Axis         := AxisRef;
	fbMoveAbs.Position     := TargetPos;
	fbMoveAbs.Velocity     := TargetVel;
	fbMoveAbs.Acceleration := Acc;
	fbMoveAbs.Deceleration := Dec;
	fbMoveAbs();

	fbMoveAdd.Axis         := AxisRef;
	// durante PRE_HOME torna a 0 ANDANDO INDIETRO (distanza = -posizione attuale)
	// alla velocita' di homing IMPOSTABILE (HomingVel); l'asse rotativo non
	// fa il "giro lungo".
	IF Step = STEP_PRE_HOME THEN
		fbMoveAdd.Distance := -ActualPos;
		IF HomingVel > 1.0 THEN
			fbMoveAdd.Velocity := HomingVel;
		ELSE
			fbMoveAdd.Velocity := HomingVelocity;   // fallback costante
		END_IF;
	ELSE
		fbMoveAdd.Distance := TargetPos;
		fbMoveAdd.Velocity := TargetVel;
	END_IF;
	fbMoveAdd.Acceleration := Acc;
	fbMoveAdd.Deceleration := Dec;
	fbMoveAdd();

	//--------------------------------------------------
	// FEEDBACK
	//--------------------------------------------------
	fbReadPos.Axis    := AxisRef;
	fbReadPos.Enable  := TRUE;
	fbReadPos();
	ActualPos := fbReadPos.Position;

	fbReadVel.Axis    := AxisRef;
	fbReadVel.Enable  := TRUE;
	fbReadVel();
	ActualVel := fbReadVel.Velocity;

	//--------------------------------------------------
	// POSITION CONVERSION
	//--------------------------------------------------
	ActualPosDeg := ActualPos;
	ActualPosM   := (ActualPosDeg / 360.0) * 3.14159 * PulleyDiameter / GearRatio;
	ActualVelM   := (ActualVel   / 360.0) * 3.14159 * PulleyDiameter / GearRatio;

	//--------------------------------------------------
	// ERROR
	//--------------------------------------------------
	fbReadError.Axis   := AxisRef;
	fbReadError.Enable := TRUE;
	fbReadError();
	Error   := fbReadError.Error;
	ErrorID := fbReadError.ErrorID;

	//--------------------------------------------------
	// STATUS
	//--------------------------------------------------
	fbReadStatus.Axis   := AxisRef;
	fbReadStatus.Enable := TRUE;
	fbReadStatus();

	IF fbReadStatus.StandStill THEN
		Status := ST_STANDSTILL;
	END_IF;
	IF fbReadStatus.ContinuousMotion THEN
		Status := ST_MOVING_CONT;
	END_IF;
	IF fbReadStatus.DiscreteMotion THEN
		Status := ST_MOVING_DISC;
	END_IF;

END_FUNCTION_BLOCK