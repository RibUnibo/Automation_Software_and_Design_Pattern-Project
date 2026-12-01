PROGRAM _CYCLIC

//--------------------------------------------------
// BLINK SYSTEM
//--------------------------------------------------
	BlinkSys(EnableBlink := TRUE); // sempre attivo, usiamo .Led dove serve

	//--------------------------------------------------
	// EDGE DETECTION
	//--------------------------------------------------
	PowerEdge     := BtnPower   AND NOT PowerPrev;     // fronte salita -> accensione
//	PowerFallEdge := NOT BtnPower AND PowerPrev;       // fronte discesa -> spegnimento
	StopEdge     := BtnStop    AND NOT StopPrev;
//	StopFallEdge := NOT BtnStop AND StopPrev;
	ErrorEdge    := BtnError   AND NOT ErrorPrev;
	ProductEdge := ConfirmBtn AND NOT ProductPrev;
	StartEdge   := BtnStart   AND NOT StartPrev;

	PowerPrev   := BtnPower;
	StopPrev    := BtnStop;
	ErrorPrev   := BtnError;
	ProductPrev := ConfirmBtn;
	StartPrev   := BtnStart;

	//--------------------------------------------------
	// LATCH PRODOTTO (trigger / ConfirmBtn) + ERRORE
	// - In WAIT_PRODUCT o CUTTING l'impulso viene memorizzato (latch) e
	//   consumato appena si torna in WAIT_PRODUCT.
	// - DURANTE decelerazione (CONVEYOR_STOPPING) o accelerazione (RESUME)
	//   premere il trigger e' un ERRORE: la macchina va in MACHINE_ERROR
	//   (DI6 lampeggia rosso); si esce solo col reset rosso o col power.
	//--------------------------------------------------
	IF MachinePowered AND ProductEdge AND NOT MachinePaused THEN
		IF State = CONVEYOR_STOPPING OR State = RESUME THEN
			MachineError := TRUE;
			State        := MACHINE_ERROR;
		ELSIF State = WAIT_PRODUCT OR State = CUTTING THEN
			ProductPending := TRUE;
		END_IF;
	END_IF;

	//--------------------------------------------------
	// SYSTEM CHECK
	//--------------------------------------------------
	// La velocita' di marcia del nastro (ConveyorVelocity) si imposta a runtime
	// (knob 0, da WAIT_START in poi) quindi a CHECK_SYSTEM e' ancora 0: NON va
	// usata come precondizione. La condizione corretta e' che sia stato
	// configurato un tetto di velocita' nastro (MaxConveyorVel > 0), altrimenti
	// il nastro non potrebbe mai muoversi (la richiesta viene clampata al tetto).
	SystemOK :=
	NOT ConveyorError AND
	NOT KnifeError    AND
	KnifeVelocity  > 0.0 AND
	MaxConveyorVel > 0.0;

	//--------------------------------------------------
	// POWER (a LIVELLO): BtnPower e' un segnale MANTENUTO
	//   - hardware: interruttore rotativo DI1 (tiene lo stato)
	//   - simulazione: pulsante giallo reso mantenuto via latch in SIM_INPUT
	// Fronte di SALITA  -> accensione (homing immediato -> POWERON_HOME)
	// Fronte di DISCESA -> spegnimento (azzeramento totale)
	//--------------------------------------------------
	IF PowerEdge THEN
		// ACCESO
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
		// SPENTO -> AZZERAMENTO TOTALE (come spegnere la macchina)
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

		// velocita' e valori selezionati con i knob -> tutto a 0
		MaxConveyorVel       := 0.0;
		RequestedConveyorVel := 0.0;
		ConveyorVelocity     := 0.0;
		RequestedKnifeVel    := 0.0;
		KnifeVelocity        := 0.0;

	END_IF;

	//--------------------------------------------------
	// STOP BUTTON (toggle grande) blocca tutto; rilascio -> AUTO_INIT
	//--------------------------------------------------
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
		// pulizia difensiva: niente init/enable appesi
		ConveyorEnable     := FALSE;
		KnifeEnable        := FALSE;
		ConveyorStopReq    := FALSE;
		InitializeConveyor := FALSE;
		InitializeKnife    := FALSE;

	END_IF;

	//--------------------------------------------------
	// MAIN FSM
	//--------------------------------------------------
	IF MachinePowered THEN

		//--------------------------------------------------
		// START/STOP con BtnStart (pulsante verde):
		// pausa / ripresa. Effetto IMMEDIATO solo in WAIT_PRODUCT (nastro in
		// marcia libera). Se premuto DURANTE il ciclo di taglio
		// (CONVEYOR_STOPPING, CUTTING, RESUME) la pausa NON interrompe il
		// taglio: la richiesta viene memorizzata e applicata appena si torna
		// in WAIT_PRODUCT (taglio finito -> blocca il nastro).
		//--------------------------------------------------
		IF StartEdge THEN
			IF State = WAIT_PRODUCT OR State = CONVEYOR_STOPPING OR State = RESUME THEN
				// marcia libera / decelerazione / accelerazione: STOP immediato
				// (feed-hold). Alla ripresa il nastro completa il pezzo mancante
				// fino allo stesso punto di taglio (o fino al regime), con la
				// rampa ricalcolata sullo spazio residuo (vedi CONVEYOR).
				MachinePaused     := NOT MachinePaused;
				StartPausePending := FALSE;
			ELSIF State = CUTTING THEN
				// durante il taglio NON interrompere la lama: memorizza la
				// richiesta (toggle) e applicala a fine taglio.
				StartPausePending := NOT StartPausePending;
			END_IF;
		END_IF;

		CASE State OF

			//------------------------------------------
			// POWERON_HOME - homing automatico ad ogni accensione
			// (coltello rientra fisicamente alla home), poi WAIT_START
			//------------------------------------------
			POWERON_HOME:
				ConveyorEnable := FALSE;
				KnifeEnable    := FALSE;
				KnobVelActive  := FALSE;

				IF NOT InitializeConveyor AND NOT InitializeKnife THEN
					State := WAIT_START;
				END_IF;

				//------------------------------------------
				// WAIT_START
				//------------------------------------------
			WAIT_START:
				ConveyorEnable     := FALSE;
				KnifeEnable        := FALSE;
				InitializeConveyor := FALSE;
				InitializeKnife    := FALSE;
				MaxConveyorLocked  := FALSE;
				KnobVelActive      := TRUE;   // knob 0 attivo

				IF StartEdge THEN
					State := CHECK_SYSTEM;
				END_IF;

				//------------------------------------------
				// CHECK_SYSTEM
				//------------------------------------------
			CHECK_SYSTEM:
				KnobMaxActive  := TRUE;   // knob 1 attivo -> MaxConveyorVel
				KnobVelActive  := TRUE;   // knob 0 attivo -> ConveyorVelocity

				IF StartEdge AND SystemOK THEN
					// blocca knob 1, MaxConveyorVel congelata
					KnobMaxActive     := FALSE;
					MaxConveyorLocked := TRUE;

					InitializeConveyor := TRUE;
					InitializeKnife    := TRUE;

					State := INIT;
				END_IF;

				//------------------------------------------
				// INIT � aspetta homing entrambi gli assi
				//------------------------------------------
			INIT:
				KnobVelActive  := TRUE;
				ConveyorEnable := FALSE;
				KnifeEnable    := FALSE;

				// quando entrambi i task segnalano done
				IF NOT InitializeConveyor AND NOT InitializeKnife THEN
					ConveyorEnable := TRUE;
					State          := WAIT_PRODUCT;
				END_IF;

				//------------------------------------------
				// WAIT_PRODUCT � conveyor gira
				//------------------------------------------
			WAIT_PRODUCT:
				ConveyorEnable := TRUE;
				KnifeEnable    := FALSE;
				KnobVelActive  := TRUE;

				IF ProductPending AND NOT MachinePaused THEN
					// consuma il prodotto memorizzato
					ProductPending := FALSE;

					ConveyorEnable  := TRUE;
					ConveyorStopReq := TRUE;

					State := CONVEYOR_STOPPING;
				END_IF;

				//------------------------------------------
				// CONVEYOR_STOPPING � movimento additivo poi stop
				//------------------------------------------
			CONVEYOR_STOPPING:
				ConveyorEnable := TRUE;
				KnifeEnable    := FALSE;

				IF ConveyorStopped THEN
					ConveyorStopReq := FALSE;
					KnifeEnable     := TRUE;
					State           := CUTTING;
				END_IF;

				//------------------------------------------
				// CUTTING � taglio automatico
				//------------------------------------------
			CUTTING:
				ConveyorEnable := FALSE;
				KnifeEnable    := TRUE;

				IF KnifeDone THEN
					KnifeEnable    := FALSE;
					IF StartPausePending THEN
						// pausa richiesta durante il taglio: ferma il nastro SUBITO a
						// fine taglio, PRIMA della riaccelerazione (niente resume vel).
						StartPausePending := FALSE;
						MachinePaused     := TRUE;
						State             := WAIT_PRODUCT;
					ELSE
						ConveyorEnable := TRUE;
						State          := RESUME;
					END_IF;
				END_IF;

				//------------------------------------------
				// RESUME � conveyor riparte
				//------------------------------------------
			RESUME:
				ConveyorEnable := TRUE;
				KnifeEnable    := FALSE;

				// In RESUME (accelerazione) BtnStart fa STOP immediato via
				// MachinePaused; il nastro completa la rampa alla ripresa.
				IF ConveyorReady THEN
					State := WAIT_PRODUCT;
				END_IF;

				//------------------------------------------
				// STOPPED � fermo totale
				// Esce quando BtnStop torna OFF (StopFallEdge)
				// La potenza al motore NON viene tolta qui
				//------------------------------------------
			STOPPED:
				ConveyorEnable     := FALSE;
				KnifeEnable        := FALSE;
				ConveyorStopReq    := FALSE;
				KnobVelActive      := FALSE;
				KnobMaxActive      := FALSE;

				IF ErrorEdge AND NOT BtnStop THEN
					// reset errori (potenza motore intatta, BtnStop gia OFF)
					ConveyorError      := FALSE;
					KnifeError         := FALSE;
					InitializeConveyor := FALSE;
					InitializeKnife    := FALSE;

					// se RetainVelocityOnReset = FALSE azzera anche le velocita
					IF NOT RetainVelocityOnReset THEN
						MaxConveyorVel       := 0.0;
						KnifeVelocity        := 0.0;
						RequestedKnifeVel    := 0.0;
						RequestedConveyorVel := 0.0;
						MaxConveyorLocked    := FALSE;
					END_IF;

					State := AUTO_INIT;
				END_IF;

				//------------------------------------------
				// AUTO_INIT � homing automatico dopo stop
				// ForceRehome resetta assi a IDLE senza togliere potenza
				// Dopo 3 cicli (30 ms) parte il re-homing
				//------------------------------------------
			AUTO_INIT:
				ConveyorEnable := FALSE;
				KnifeEnable    := FALSE;
				ForceRehome    := TRUE;
				AutoInitCount  := AutoInitCount + 1;
				// NB: il ritorno a home del coltello su reset e' gestito da
				// KN_RESET_HOME (ForceRehome); il coltello fa comunque sempre
				// HomeMoveBackward all'homing di accensione.

				IF AutoInitCount >= 3 AND NOT BtnStop THEN
					ForceRehome   := FALSE;
					AutoInitCount := 0;

					// HOMING su reset: entrambi gli assi tornano alla
					// posizione iniziale (coltello indietro, nastro home sul posto)
					InitializeConveyor := TRUE;
					InitializeKnife    := TRUE;
					State              := RESET_HOMING;
				END_IF;

				//------------------------------------------
				// RESET_HOMING - attende fine homing dei due assi,
				// poi torna a WAIT_START (velocita' gia' azzerate dal reset)
				//------------------------------------------
			RESET_HOMING:
				ConveyorEnable := FALSE;
				KnifeEnable    := FALSE;

				IF NOT InitializeConveyor AND NOT InitializeKnife THEN
					State := WAIT_START;
				END_IF;

				//------------------------------------------
				// MACHINE_ERROR - trigger premuto durante decel/accel.
				// Assi fermi (MachineError forza lo stop in CONVEYOR/KNIFE),
				// DI6 lampeggia rosso. Si esce SOLO col reset rosso (ErrorEdge)
				// -> rehoming, oppure col power button.
				//------------------------------------------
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

					State := AUTO_INIT;   // rehoming poi WAIT_START
				END_IF;

		END_CASE;

	END_IF;

	//--------------------------------------------------
	// LED - mappatura su specifiche esercizio
	// DI3 (LedRun)     : lampeggia verde = ready/init/homing ; fisso verde = running
	// DI4 (LedRunning) : fisso rosso = macchina in moto (lampeggia se in pausa)
	// DI6 (LedError)   : lampeggia rosso = errore / stopped
	//--------------------------------------------------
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
			LedRun     := BlinkSys.Led;   // DI3 lampeggia verde (pronto/init/homing)
			LedRunning := FALSE;
			LedError   := FALSE;
		WAIT_PRODUCT:
			LedProduct := FALSE;
			LedRun     := TRUE;
			LedRunning := TRUE;
			LedError   := FALSE;			
		CONVEYOR_STOPPING:
			LedProduct := BlinkSys.Led;		// DI5 lampeggia per cutter occupato in taglio
			LedRun     := FALSE;
			LedRunning := FALSE;
			LedError   := FALSE;
		CUTTING:
			LedProduct := BlinkSys.Led;		// DI5 lampeggia per cutter occupato in taglio
			LedRun     := FALSE;
			LedRunning := FALSE;
			LedError   := FALSE;
		RESUME:
			LedProduct := BlinkSys.Led;		// DI5 lampeggia per cutter occupato in taglio
			LedRun     := TRUE;            // DI3 fisso verde (in marcia)
			LedRunning := TRUE;            // DI4 fisso rosso (macchina in moto)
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
			LedError   := BlinkSys.Led;   // DI6 lampeggia rosso (errore/fermo)

	END_CASE;

	//--------------------------------------------------
	// PAUSA (start/stop): segnala il feed-hold facendo lampeggiare DI4
	// invece di tenerlo fisso rosso.
	//--------------------------------------------------
	IF MachinePaused THEN
		LedRunning := BlinkSys.Led;
	END_IF;

END_PROGRAM
