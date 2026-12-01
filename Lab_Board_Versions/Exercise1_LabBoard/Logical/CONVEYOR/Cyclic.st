PROGRAM _CYCLIC

//--------------------------------------------------
// DISTANCE CONVERSION - fotocellula a cutter in gradi
// NOTA: usiamo CutDistance da Global.var
//--------------------------------------------------
	IF CutDistance > 0.0 THEN
		CutDistanceM := CutDistance;  // Sincronizza da variabile globale
	END_IF;

	TargetPosDeg := (CutDistanceM * 360.0 * GearRatio)
	/ (3.14159 * PulleyDiameter);

	// Distanza (corta) entro cui fermare il nastro quando si usa
	// BtnStart per bloccarlo (pausa). Molto piu' corta di CutDistance.
	PauseStopPosDeg := (PauseStopDistanceM * 360.0 * GearRatio)
	/ (3.14159 * PulleyDiameter);

	//--------------------------------------------------
	// POWEROFF - priorita massima
	//--------------------------------------------------
	IF NOT MachinePowered THEN
		MotionCommand  := CMD_POWEROFF;
		ConveyorStopped := FALSE;
		ConveyorReady   := FALSE;

		IF ConveyorAxis.MotionDone THEN
			State := CV_IDLE;
		END_IF;

		//--------------------------------------------------
		// FSM NORMALE
		//--------------------------------------------------
	ELSE

		//--------------------------------------------------
		// REHOME REQUEST - forza ritorno a CV_IDLE
		//--------------------------------------------------
		IF ForceRehome THEN
			// RESET: NON spegnere -> asse referenziato -> ritorno CONTROLLATO
			// alla home di power-on a HomingVel.
			AxisEnable    := TRUE;
			MotionCommand := CMD_STOP;
			State         := CV_RESET_HOME;
		END_IF;

		//--------------------------------------------------
		// PAUSE (start/stop) - feed hold
		// BtnStart in marcia ferma il nastro mantenendo il punto esatto;
		// alla ripresa continua da dove si era fermato.
		//--------------------------------------------------
		IF MachinePaused THEN
			IF State = CV_RUNNING OR State = CV_ACCELERATING OR State = CV_POSITIONING THEN

				IF State = CV_POSITIONING THEN
					PausePrevState := CV_POSITIONING;   // ripresa posizionamento assoluto
				ELSE
					PausePrevState := CV_RUNNING;       // ripresa in velocita'
				END_IF;

				// STOP CORTO: ferma il nastro entro PauseStopDistanceM
				// (spazio molto piu' corto della distanza di taglio).
				// Dec = v^2 / (2 * d_pausa), calcolata sulla velocita' ATTUALE,
				// cosi' lo spazio di arresto resta costante e breve.
				IF PauseStopPosDeg > 0.1 AND ABS(ConveyorAxis.ActualVel) > 0.1 THEN
					ConveyorDec := (ConveyorAxis.ActualVel * ConveyorAxis.ActualVel)
					/ (2.0 * PauseStopPosDeg);
				ELSE
					ConveyorDec := 500.0;
				END_IF;
				IF ConveyorDec < 1.0     THEN ConveyorDec := 1.0;     END_IF;
				IF ConveyorDec > 20000.0 THEN ConveyorDec := 20000.0; END_IF;

				MotionCommand := CMD_STOP;
				ConveyorReady := FALSE;
				State         := CV_PAUSED;
			END_IF;
		END_IF;

		CASE State OF

			//------------------------------------------
			// CV_IDLE - asse spento, aspetta init
			//------------------------------------------
			CV_IDLE:
				AxisEnable      := FALSE;
				MotionCommand   := CMD_STOP;
				ConveyorStopped := FALSE;
				ConveyorReady   := FALSE;

				IF InitializeConveyor THEN
					AxisEnable := TRUE;
					State      := CV_HOMING;
				END_IF;

				//------------------------------------------
				// CV_HOMING - aspetta power + homing done
				//------------------------------------------
			CV_HOMING:
				IF ConveyorAxis.MotionDone THEN
					// memorizza la posizione di HOME fissata a questo power-on:
					// e' qui che il reset riportera' il nastro
					ConveyorHomePos    := ConveyorAxis.ActualPosDeg;
					InitializeConveyor := FALSE;
					State              := CV_READY;
				END_IF;

				//------------------------------------------
				// CV_READY - asse pronto, aspetta abilitazione
				//------------------------------------------
			CV_READY:
				MotionCommand   := CMD_STOP;
				ConveyorStopped := TRUE;
				ConveyorReady   := FALSE;

				// RE-INIT da CV_READY: dopo uno Stop+Reset l'asse NON torna in
				// CV_IDLE (la potenza resta ON), quindi resta in CV_READY. Se il
				// MAIN richiede di nuovo l'homing (InitializeConveyor) bisogna
				// rispondere anche da qui, altrimenti il flag non viene mai
				// azzerato e il MAIN resta bloccato in INIT.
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

				// aggiorna velocita in tempo reale
				TargetVelocity := ConveyorVelocity;

				// se velocita scende a zero fermati pulito
				IF ConveyorVelocity <= 0.0 THEN
					MotionCommand := CMD_STOP;
					State         := CV_READY;
				END_IF;

				IF NOT ConveyorEnable THEN
					MotionCommand := CMD_STOP;
					State         := CV_READY;
				END_IF;

				//------------------------------------------
				// TRIGGER RICEVUTO: INIZIO FASE DI DECELERAZIONE
				// Quando ConveyorStopReq = TRUE, il conveyor inizia a decelerare
				// verso la posizione di taglio (CutDistanceM)
				//------------------------------------------
				IF ConveyorStopReq THEN
					// --- POSIZIONAMENTO SOTTO LA LAMA (exercise step 3) ---
					// Il prodotto deve avanzare di una distanza predefinita
					// (CutDistance) e fermarsi sotto la lama.
					// Decelerazione calcolata da formula cinematica:
					//      Dec = v^2 / (2 * d)
					//   v = velocita' iniziale del nastro (deg/s)
					//   d = distanza di taglio TargetPosDeg (deg)
					// Uso MC_MoveAbsolute verso un target ASSOLUTO catturato ora
					// (= posizione attuale + d). Cosi' il punto di arrivo e' fisso
					// e il nastro non "sfora" per poi tornare indietro.
					DecelInitVel    := TargetVelocity;                       // velocita' iniziale
					CutTargetPosDeg := ConveyorAxis.ActualPosDeg + TargetPosDeg; // punto di taglio (assoluto)

					IF TargetPosDeg > 0.1 AND DecelInitVel > 0.1 THEN
						ConveyorDec := (DecelInitVel * DecelInitVel) / (2.0 * TargetPosDeg);
					ELSE
						ConveyorDec := ConveyorAcc;          // fallback di sicurezza
					END_IF;
					// margine anti-overshoot: decelera un filo piu' forte cosi'
					// l'arrivo e' netto, senza sforare il punto di taglio.
					ConveyorDec := ConveyorDec * DecelSafetyFactor;
					IF ConveyorDec < 1.0     THEN ConveyorDec := 1.0;     END_IF;
					IF ConveyorDec > 20000.0 THEN ConveyorDec := 20000.0; END_IF;

					TargetPosition := CutTargetPosDeg;       // posizione assoluta del taglio
					TargetVelocity := DecelInitVel;          // mantiene v, poi decelera
					MotionCommand  := CMD_POSITION;          // MC_MoveAbsolute
					ConveyorReady  := FALSE;
					State          := CV_POSITIONING;
				END_IF;

				//------------------------------------------
				// CV_POSITIONING - decelerazione in corso fino a CutDistanceM
				// Monitora la distanza percorsa e applica la decelerazione calcolata
				//------------------------------------------
			CV_POSITIONING:
				// MC_MoveAbsolute in corso verso CutTargetPosDeg: il nastro percorre
				// la distanza di taglio decelerando (Dec da formula) e si ferma
				// esattamente sotto la lama.
				// IMPORTANTE: mantenere CMD_POSITION, NON forzare CMD_STOP qui
				// (interromperebbe il posizionamento).
				ConveyorStopped := FALSE;
				ConveyorReady   := FALSE;
				MotionCommand   := CMD_POSITION;

				// Il guard su ActualVel < 1.0 evita la falsa transizione dovuta
				// al MotionDone residuo della modalita' velocita': si passa a
				// CV_STOPPED solo quando il posizionamento e' davvero finito (v~0).
				IF ConveyorAxis.MotionDone AND (ABS(ConveyorAxis.ActualVel) < 1.0) THEN
					ConveyorStopped := TRUE;
					State           := CV_STOPPED;
				END_IF;

				//------------------------------------------
				// CV_STOPPED - fermo, aspetta fine taglio
				// Il cutter sta facendo il suo lavoro
				//------------------------------------------
			CV_STOPPED:
				MotionCommand   := CMD_STOP;
				ConveyorStopped := TRUE;
				ConveyorReady   := FALSE;

				// Quando il main disabilita il conveyor (durante il taglio finito)
				// aspettiamo che venga riabilitato per partire
				IF NOT ConveyorEnable THEN
					State := CV_WAIT_RESUME;
				END_IF;

				//------------------------------------------
				// CV_WAIT_RESUME - taglio finito, aspetta enable
				// Poi riparte ad accelerare verso regime di velocita
				//------------------------------------------
			CV_WAIT_RESUME:
				MotionCommand   := CMD_STOP;
				ConveyorStopped := TRUE;
				ConveyorReady   := FALSE;

				IF ConveyorEnable AND NOT MachinePaused THEN
					// Avvia accelerazione verso velocita nominale (rampa con ConveyorAcc)
					TargetVelocity := ConveyorVelocity;
					ConveyorDec    := 30.0;
					MotionCommand  := CMD_VELOCITY;
					State          := CV_ACCELERATING;
				END_IF;

				//------------------------------------------
				// CV_ACCELERATING - rampa di accelerazione post-taglio
				// Speculare a CV_POSITIONING: aspetta che la velocita raggiunga il regime
				//------------------------------------------
			CV_ACCELERATING:
				// Accelerazione in corso: fbMoveVel rampa verso ConveyorVelocity con ConveyorAcc
				// MotionDone = TRUE quando InVelocity @ target (regime raggiunto)
				
				ConveyorReady   := FALSE;
				MotionCommand   := CMD_VELOCITY;
				TargetVelocity  := ConveyorVelocity;

				IF ConveyorAxis.MotionDone THEN
					ConveyorStopped := FALSE;
					ConveyorReady   := TRUE;
					State           := CV_RUNNING;
				END_IF;

				//------------------------------------------
				// CV_PAUSED - feed hold (start/stop)
				// nastro fermo; alla ripresa continua dal punto esatto
				//------------------------------------------
			CV_PAUSED:
				ConveyorStopped := FALSE;
				ConveyorReady   := FALSE;
				MotionCommand   := CMD_STOP;

				IF NOT MachinePaused THEN
					IF PausePrevState = CV_POSITIONING THEN
						// riprende il posizionamento verso lo STESSO punto di taglio:
						// il "pezzo mancante" e' la distanza residua fino al taglio.
						// Lo spazio e' minore -> ricalcola una DECELERAZIONE PIU'
						// FORTE (Dec = v^2 / (2*d_residuo)) cosi' il nastro si ferma
						// esatto sotto la lama senza sforare.
						DecRemainingDeg := CutTargetPosDeg - ConveyorAxis.ActualPosDeg;
						IF DecRemainingDeg > 0.1 AND DecelInitVel > 0.1 THEN
							ConveyorDec := (DecelInitVel * DecelInitVel)
							/ (2.0 * DecRemainingDeg);
							ConveyorDec := ConveyorDec * DecelSafetyFactor;
							IF ConveyorDec < 1.0     THEN ConveyorDec := 1.0;     END_IF;
							IF ConveyorDec > 20000.0 THEN ConveyorDec := 20000.0; END_IF;
						END_IF;

						TargetPosition := CutTargetPosDeg;   // assoluto, gia' catturato
						TargetVelocity := DecelInitVel;
						MotionCommand  := CMD_POSITION;       // MC_MoveAbsolute
						State          := CV_POSITIONING;
					ELSE
						// riprende la marcia: riaccelera verso la velocita' nominale
						TargetVelocity := ConveyorVelocity;
						ConveyorDec    := 30.0;
						MotionCommand  := CMD_VELOCITY;
						State          := CV_ACCELERATING;
					END_IF;
				END_IF;

				//------------------------------------------
				// CV_RESET_HOME - RESET: torna alla HOME di power-on con
				// movimento CONTROLLATO a HomingVel (drive ON, referenziato)
				//------------------------------------------
			CV_RESET_HOME:
				AxisEnable      := TRUE;
				MotionCommand   := CMD_STOP;
				ConveyorStopped := FALSE;
				ConveyorReady   := FALSE;

				IF InitializeConveyor AND ConveyorAxis.Step = STEP_IDLE THEN
					IF ABS(ConveyorAxis.ActualPosDeg - ConveyorHomePos) > 0.5 THEN
						TargetPosition := ConveyorHomePos;   // home fissata a power-on
						TargetVelocity := HomingVel;         // velocita' bassa fissa
						ConveyorDec    := ConveyorAcc;
						MotionCommand  := CMD_POSITION;      // MC_MoveAbsolute
						State          := CV_RESET_WAIT;
					ELSE
						// gia' a home: niente movimento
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

	//--------------------------------------------------
	// EMERGENCY STOP (fungo BtnStop o MachineError): rallentamento BRUSCHISSIMO.
	// Priorita' su tutto: forza CMD_STOP con decelerazione altissima
	// (EmergencyDec), senza toccare i parametri di moto normali.
	//--------------------------------------------------
	IF (BtnStop OR MachineError) AND MachinePowered THEN
		MotionCommand  := CMD_STOP;
		ConveyorReady  := FALSE;
		ConveyorDecEff := EmergencyDec;
	ELSE
		ConveyorDecEff := ConveyorDec;
	END_IF;

	//--------------------------------------------------
	// AXIS CALL
	//--------------------------------------------------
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

	//--------------------------------------------------
	// FEEDBACK POSIZIONE REALE (guard contro valori garbage ACP10)
	//--------------------------------------------------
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

	//--------------------------------------------------
	// DISTANCE TRACKING
	//--------------------------------------------------
	DeltaPosM := ConveyorAxis.ActualPosM - PrevPosM;
	IF DeltaPosM > 0.0 THEN
		TotalDistanceM := TotalDistanceM + DeltaPosM;
	END_IF;
	PrevPosM := ConveyorAxis.ActualPosM;

	// totali globali visibili da visualizzatore
	TotalDistanceCm  := TotalDistanceM * 100.0;
	TotalRevolutions := (TotalDistanceM * GearRatio) / (3.14159 * PulleyDiameter);

	//--------------------------------------------------
	// SPENTO -> azzera display posizione/velocita'/odometro
	//--------------------------------------------------
	IF NOT MachinePowered THEN
		ConveyorActualPosition := 0.0;
		ConveyorActualVelocity := 0.0;
		TotalDistanceM   := 0.0;
		TotalDistanceCm  := 0.0;
		TotalRevolutions := 0.0;
		PrevPosM         := ConveyorAxis.ActualPosM;
	END_IF;

END_PROGRAM
