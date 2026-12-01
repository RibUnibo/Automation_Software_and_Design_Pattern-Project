PROGRAM _CYCLIC

//--------------------------------------------------
// AUTO-DETECT modalita: simulazione o hardware reale
// DiagCpuIsSimulated() dalla libreria AsIODiag:
//   > 0  =  Industrial Physics (simulazione)
//   = 0  =  Basetta fisica
//--------------------------------------------------
// SimOverride = TRUE  -> forza modalita IP (default, sicuro)
// SimOverride = FALSE -> DiagCpuIsSimulated() decide automaticamente
// Per basetta reale: SimOverride := FALSE dalla watch window
	//IsSimulated := SimOverride OR (DiagCpuIsSimulated() > 0);
	IsSimulated := (DiagCpuIsSimulated() > 0);
	
	IF IsSimulated THEN

		//--------------------------------------------------
		// MODALITA SIMULAZIONE - Industrial Physics
		//--------------------------------------------------

		// BUTTONS
		BtnStart   := ComTCP_SimInputs.Start_Button_ButtonPress;
		BtnPower   := ComTCP_SimInputs.Yellow_Button_ButtonPress;
		BtnStop    := ComTCP_SimInputs.Emergency_Button_ButtonToggle;
		ConfirmBtn := ComTCP_SimInputs.White_Button_ButtonPress;
		BtnError   := ComTCP_SimInputs.Stop_Button_ButtonPress;

		// Imposta qui il valore massimo in uscita dalla manopola del simulatore
		// (2.09439588 equivale a 120 gradi in radianti, tipico di IP)
		KNOB_SIM_MAX := 2.09439588; 

		// KNOB 1 -> MaxConveyorVel  (Scala: 0 .. MaxConveyorCeiling [es. 200])
		// KNOB 2 -> RequestedKnifeVel (Scala: 0 .. MaxKnifeVel)
		IF KnobMaxActive AND NOT MaxConveyorLocked THEN

			// 1. Lettura e limitazione Knob 1 (Nastro Max)
			RawKnob1 := ComTCP_SimInputs.Knob_1_AXIS;
			IF RawKnob1 < 0.0 THEN RawKnob1 := 0.0; END_IF;
			IF RawKnob1 > KNOB_SIM_MAX THEN RawKnob1 := KNOB_SIM_MAX; END_IF;

			// Proporzione diretta
			MaxConveyorVel := (RawKnob1 / KNOB_SIM_MAX) * MaxConveyorCeiling; 


			// 2. Lettura e limitazione Knob 2 (Coltello Richiesto)
			RawKnob2 := ComTCP_SimInputs.Knob_2_AXIS;
			IF RawKnob2 < 0.0 THEN RawKnob2 := 0.0; END_IF;
			IF RawKnob2 > KNOB_SIM_MAX THEN RawKnob2 := KNOB_SIM_MAX; END_IF;

			// Proporzione diretta
			RequestedKnifeVel := (RawKnob2 / KNOB_SIM_MAX) * MaxKnifeVel;

		END_IF;

		// KNOB 0 -> RequestedConveyorVel (Scala: 0 .. MaxConveyorVel)
		IF KnobVelActive THEN

			// 3. Lettura e limitazione Knob 0 (Nastro Richiesto)
			RawKnob0 := ComTCP_SimInputs.Knob_0_AXIS;
			IF RawKnob0 < 0.0 THEN RawKnob0 := 0.0; END_IF;
			IF RawKnob0 > KNOB_SIM_MAX THEN RawKnob0 := KNOB_SIM_MAX; END_IF;

			// Proporzione diretta
			RequestedConveyorVel := (RawKnob0 / KNOB_SIM_MAX) * MaxConveyorVel;

		END_IF;

	ELSE
		//--------------------------------------------------
		// MODALITA REALE - Basetta B&R fisica
		//--------------------------------------------------
		// Bottoni/LED basetta (IoMap.iom). I DI sono mappati su variabili RAW
		// (HW_DIx_Raw) e qui assegnati ai pulsanti: cosi' nessuna variabile e'
		// scritta sia dall'I/O sia dal codice (in simulazione il latch del power
		// non viene calpestato dall'immagine di ingresso). Schema UNICO:
		//   DI1 -> ::BtnPower   (interruttore rotativo, MANTENUTO, a livello)
		//   DI2 -> ::BtnStop    (interruttore rotativo, emergenza)
		//   DI3 -> ::BtnStart   (pulsante)   + LED ::LedRun     (DO3)
		//   DI4 -> (spare)                   + LED ::LedRunning (DO4)
		//   DI5 -> ::ConfirmBtn (trigger)
		//   DI6 -> ::BtnError   (reset)      + LED ::LedError   (DO6)
		//
		// P1 (AnalogInput01 -> ::HW_P1_Raw, INT 0..32767) -> velocita nastro
		// P2 (AnalogInput02 -> ::HW_P2_Raw, INT 0..32767) -> velocita coltello
		//--------------------------------------------------
		BtnPower   := HW_DI1_Raw;   // rotativo mantenuto -> power a livello
		BtnStop    := HW_DI2_Raw;   // rotativo mantenuto -> emergenza
		BtnStart   := HW_DI3_Raw;
		ConfirmBtn := HW_DI5_Raw;
		BtnError   := HW_DI6_Raw;

		// TETTO VELOCITA' NASTRO FISSO (solo hardware): sulla basetta ci sono solo
		// due pot (P1=nastro, P2=coltello), non c'e' un terzo comando per il tetto.
		// Lo fissiamo qui cosi' P1 scala 0..MaxConveyorVel e SystemOK (MaxConveyorVel>0)
		// e' soddisfatto. In Industrial Physics questo ramo NON viene eseguito
		// (ci pensa il knob 1), quindi non serve rimuoverlo per la simulazione.
		MaxConveyorVel := 573.24;   // <-- valore fisso, regolabile (<= MaxConveyorCeiling)

		// FILTRO ANTI-JITTER sui pot (passa-basso a media esponenziale): i
		// potenziometri sono rumorosi e senza filtro la velocita' "balla".
		// NB: verificare che il range raw del modulo AI sia davvero 0..32767
		// (alcuni moduli sono 0..65535 o con segno) prima di fidarsi dello /32767.
		P1Filt := P1Filt + (INT_TO_REAL(HW_P1_Raw) - P1Filt) * AnalogFilterK;
		P2Filt := P2Filt + (INT_TO_REAL(HW_P2_Raw) - P2Filt) * AnalogFilterK;
		
		
		

		// P1 -> RequestedConveyorVel (assoluto, scala 0..MaxConveyorVel)
		IF KnobVelActive THEN
			// 1. Calcolo il valore temporaneo con la proporzione
			TempConveyorVel := P1Filt * MaxConveyorVel / 32767.0;
			
			// 2. APPLICAZIONE ISTERESI (Deadband)
			// Aggiorno la velocità effettiva SOLO se la differenza è maggiore di 0.5 unità
			IF ABS(TempConveyorVel - RequestedConveyorVel) > 0.5 THEN
				RequestedConveyorVel := TempConveyorVel;
			END_IF;
			
			// 3. Limiti di sicurezza
			IF RequestedConveyorVel < 0.0 THEN RequestedConveyorVel := 0.0; END_IF;
			IF RequestedConveyorVel > MaxConveyorVel THEN RequestedConveyorVel := MaxConveyorVel; END_IF;
		END_IF;

		// P2 -> RequestedKnifeVel (assoluto, scala 0..MaxKnifeVel, RUNTIME come P1)
		IF KnobVelActive THEN
			// 1. Calcolo il valore temporaneo
			TempKnifeVel := P2Filt * MaxKnifeVel / 32767.0;
			
			// 2. APPLICAZIONE ISTERESI (Deadband)
			IF ABS(TempKnifeVel - RequestedKnifeVel) > 0.5 THEN
				RequestedKnifeVel := TempKnifeVel;
			END_IF;
			
			// 3. Limiti di sicurezza
			IF RequestedKnifeVel < 0.0 THEN RequestedKnifeVel := 0.0; END_IF;
			IF RequestedKnifeVel > MaxKnifeVel THEN RequestedKnifeVel := MaxKnifeVel; END_IF;
		END_IF;

		// 7-SEGMENT: velocita nastro reale (intero con segno).
		// I/O Mapping: AnalogOutput01 -> ::HW_7Seg
		HW_7Seg := REAL_TO_INT(ConveyorActualVelocity);

	END_IF;

	//--------------------------------------------------
	// VEL PROTECTION - comune a entrambe le modalita
	//--------------------------------------------------
	IF VelProtectionMode THEN
		// SATURAZIONE - clamp silenzioso
		IF RequestedKnifeVel > MaxKnifeVel THEN
			KnifeVelocity := MaxKnifeVel;
		ELSE
			KnifeVelocity := RequestedKnifeVel;
		END_IF;
		IF RequestedConveyorVel > MaxConveyorVel THEN
			ConveyorVelocity := MaxConveyorVel;
		ELSE
			ConveyorVelocity := RequestedConveyorVel;
		END_IF;
	ELSE
		// ERRORE - alza flag se supera il limite
		IF RequestedKnifeVel > MaxKnifeVel THEN
			KnifeError := TRUE;
		ELSE
			KnifeVelocity := RequestedKnifeVel;
		END_IF;
		IF RequestedConveyorVel > MaxConveyorVel THEN
			ConveyorError := TRUE;
		ELSE
			ConveyorVelocity := RequestedConveyorVel;
		END_IF;
	END_IF;

	//--------------------------------------------------
	// SAFETY - clamp finale coltello
	//--------------------------------------------------
	IF KnifeVelocity < 0.0 THEN KnifeVelocity := 0.0; END_IF;
	IF KnifeVelocity > MaxKnifeVel THEN KnifeVelocity := MaxKnifeVel; END_IF;

END_PROGRAM
