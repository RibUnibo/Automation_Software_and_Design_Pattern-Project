PROGRAM _CYCLIC

//--------------------------------------------------
// POSITION CONVERSION - distanza/posizione di taglio in gradi
// La posizione finale del taglio (KnifeDistanceM) e' modificabile a RUNTIME
// dalla variabile globale KnifeDistance (come CutDistance per il nastro).
//--------------------------------------------------
	IF KnifeDistance > 0.0 THEN
		KnifeDistanceM := KnifeDistance;  // sincronizza da variabile globale
	END_IF;

	KnifePosDeg := (KnifeDistanceM * 360.0 * GearRatioKnife)
	/ (3.14159 * PulleyDiameterKnife);

	//--------------------------------------------------
	// POWEROFF � priorit� massima
	//--------------------------------------------------
	IF NOT MachinePowered THEN
		AxisCmd  := CMD_POWEROFF;
		KnifeDone := FALSE;

		IF AxisKnife.MotionDone THEN
			State := KN_IDLE;
		END_IF;

		//--------------------------------------------------
		// FSM NORMALE
		//--------------------------------------------------
	ELSE

		//--------------------------------------------------
		// REHOME REQUEST - forza ritorno a KN_IDLE
		//--------------------------------------------------
		IF ForceRehome THEN
			// RESET: NON spegnere il drive -> l'asse resta referenziato, cosi'
			// il ritorno a 0 e' un movimento CONTROLLATO a HomingVel (homing
			// visibile, non uno scatto).
			AxisEnable := TRUE;
			AxisCmd    := CMD_STOP;
			State      := KN_RESET_HOME;
		END_IF;

		//--------------------------------------------------
		// PAUSE (start/stop) - feed hold sul coltello
		// ferma il moto del coltello mantenendo il punto;
		// alla ripresa continua il taglio/ritorno da dove era.
		//--------------------------------------------------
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

			//------------------------------------------
			// KN_IDLE � asse spento, aspetta init
			//------------------------------------------
			KN_IDLE:
				AxisEnable := FALSE;
				AxisCmd    := CMD_STOP;
				KnifeDone  := FALSE;

				IF InitializeKnife THEN
					AxisEnable := TRUE;
					State      := KN_HOMING;
				END_IF;

				//------------------------------------------
				// KN_HOMING � aspetta power + homing done
				//------------------------------------------
			KN_HOMING:
				IF AxisKnife.MotionDone THEN
					InitializeKnife := FALSE;
					State           := KN_READY;
				END_IF;

				//------------------------------------------
				// KN_READY � asse pronto, aspetta abilitazione
				//------------------------------------------
			KN_READY:
				AxisCmd   := CMD_STOP;

				// KnifeDone resta TRUE finche MAIN non disabilita il coltello
				IF NOT KnifeEnable THEN
					KnifeDone := FALSE;
				END_IF;

				// RE-INIT da KN_READY: dopo uno Stop+Reset l'asse NON torna in
				// KN_IDLE (la potenza resta ON), quindi resta in KN_READY. Se il
				// MAIN richiede di nuovo l'homing (InitializeKnife) bisogna
				// rispondere anche da qui, altrimenti il flag non viene mai
				// azzerato e il MAIN resta bloccato in INIT.
				IF InitializeKnife THEN
					AxisEnable := TRUE;
					State      := KN_HOMING;
				ELSIF KnifeEnable AND NOT KnifeDone AND ConveyorStopped AND NOT MachinePaused
					AND KnifeVelocity > 0.0 THEN
					// movimento assoluto verso posizione taglio.
					// Guard KnifeVelocity > 0: ora la velocita' del coltello e'
					// regolabile a runtime; con velocita' 0 NON si avvia il taglio
					// (un MC_MoveAbsolute a velocita' 0 non finirebbe mai).
					// ConveyorStopped garantisce che il conveyor sia a standstill
					TargetPosi     := KnifePosDeg;
					TargetVelocity := KnifeVelocity;
					AxisCmd        := CMD_POSITION;
					State          := KN_FWD;
				END_IF;

				//------------------------------------------
				// KN_FWD � andata verso posizione di taglio
				//------------------------------------------
			KN_FWD:
				AxisCmd := CMD_POSITION;

				IF AxisKnife.MotionDone THEN
					AxisCmd := CMD_STOP;
					State   := KN_WAIT_STOP;
				END_IF;

				// se il main disabilita durante taglio -> abort
				IF NOT KnifeEnable THEN
					AxisCmd := CMD_STOP;
					State   := KN_READY;
				END_IF;

				//------------------------------------------
				// KN_WAIT_STOP � aspetta standstill prima di tornare
				//------------------------------------------
			KN_WAIT_STOP:
				AxisCmd := CMD_STOP;

				IF AxisKnife.Step = STEP_IDLE AND NOT MachinePaused THEN
					// ritorno a home: movimento ADDITIVO negativo.
					// Su asse rotativo l'assoluto a 0 farebbe il "giro lungo"
					// in avanti; l'additivo negativo garantisce il ritorno
					// all'indietro della distanza esatta.
					TargetPosi     := -KnifePosDeg;
					TargetVelocity := KnifeVelocity;
					AxisCmd        := CMD_ADD_MOVE;
					State          := KN_BWD;
				END_IF;

				//------------------------------------------
				// KN_BWD � ritorno a home
				//------------------------------------------
			KN_BWD:
				AxisCmd := CMD_ADD_MOVE;

				IF AxisKnife.MotionDone THEN
					AxisCmd := CMD_STOP;
					State   := KN_DONE;
				END_IF;

				// se il main disabilita durante ritorno -> completa comunque
				// il ritorno a home � sempre necessario per sicurezza

				//------------------------------------------
				// KN_DONE � taglio completato
				//------------------------------------------
			KN_DONE:
				AxisCmd   := CMD_STOP;
				KnifeDone := TRUE;   // segnala al main e al conveyor

				// torna subito a READY per prossimo ciclo
				State := KN_READY;

				//------------------------------------------
				// KN_PAUSED - feed hold (start/stop)
				// coltello fermo; alla ripresa continua andata o ritorno
				//------------------------------------------
			KN_PAUSED:
				AxisCmd   := CMD_STOP;
				KnifeDone := FALSE;

				IF NOT MachinePaused THEN
					IF KnifePrevState = KN_FWD THEN
						// riprende l'andata verso la posizione di taglio
						TargetPosi     := KnifePosDeg;
						TargetVelocity := KnifeVelocity;
						AxisCmd        := CMD_POSITION;
						State          := KN_FWD;
					ELSE
						// riprende il ritorno a home: additivo della distanza
						// rimanente (-posizione attuale -> torna a 0 all'indietro)
						TargetPosi     := -AxisKnife.ActualPosDeg;
						TargetVelocity := KnifeVelocity;
						AxisCmd        := CMD_ADD_MOVE;
						State          := KN_BWD;
					END_IF;
				END_IF;

				//------------------------------------------
				// KN_RESET_HOME - RESET: ritorno a 0 CONTROLLATO a HomingVel
				// (drive ON -> asse referenziato, niente scatto)
				//------------------------------------------
			KN_RESET_HOME:
				AxisEnable := TRUE;
				AxisCmd    := CMD_STOP;

				IF InitializeKnife AND AxisKnife.Step = STEP_IDLE THEN
					IF ABS(AxisKnife.ActualPosDeg) > 0.5 THEN
						// lontano da 0 -> ritorno controllato a HomingVel
						TargetPosi     := -AxisKnife.ActualPosDeg;
						TargetVelocity := HomingVel;
						AxisCmd        := CMD_ADD_MOVE;
						State          := KN_RESET_WAIT;
					ELSE
						// gia' a 0: homing concluso (niente movimento di distanza
						// nulla, che bloccherebbe il reset)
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

	//--------------------------------------------------
	// EMERGENCY STOP (fungo BtnStop o MachineError): rallentamento BRUSCHISSIMO
	// del coltello, senza alterare i parametri di moto normali.
	//--------------------------------------------------
	IF (BtnStop OR MachineError) AND MachinePowered THEN
		AxisCmd     := CMD_STOP;
		KnifeDecEff := EmergencyDec;
	ELSE
		KnifeDecEff := KnifeDec;
	END_IF;

	//--------------------------------------------------
	// AXIS CALL
	//--------------------------------------------------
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
	// Il coltello torna SEMPRE alla sua home meccanica (0) durante l'homing
	// di accensione: se si spegne a meta' taglio, alla riaccensione la lama
	// rientra fisicamente nella posizione iniziale invece di azzerare in loco.
	HomeMoveBackward  := TRUE,
	HomingVel         := HomingVel,
	HomeKeepPos       := FALSE
	);

	//--------------------------------------------------
	// FEEDBACK (guard contro valori garbage ACP10)
	//--------------------------------------------------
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

	//--------------------------------------------------
	// SPENTO -> azzera display posizione/velocita'
	//--------------------------------------------------
	IF NOT MachinePowered THEN
		KnifeActualPosition := 0.0;
		KnifeActualVelocity := 0.0;
	END_IF;

END_PROGRAM