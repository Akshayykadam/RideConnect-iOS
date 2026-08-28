import SwiftUI

public struct AppLanguageOption: Identifiable, Hashable {
    public var id: String { code }
    public let code: String
    public let displayName: String
    public let englishName: String
    public let flag: String
}

public class LanguageManager: ObservableObject {
    public static let shared = LanguageManager()
    
    private let userDefaultsKey = "app_language"
    
    public static let supportedLanguages: [AppLanguageOption] = [
        AppLanguageOption(code: "en", displayName: "English", englishName: "English", flag: "🇬🇧"),
        AppLanguageOption(code: "de", displayName: "Deutsch", englishName: "German", flag: "🇩🇪"),
        AppLanguageOption(code: "fr", displayName: "Français", englishName: "French", flag: "🇫🇷"),
        AppLanguageOption(code: "it", displayName: "Italiano", englishName: "Italian", flag: "🇮🇹"),
        AppLanguageOption(code: "es", displayName: "Español", englishName: "Spanish", flag: "🇪🇸")
    ]
    
    @Published public var currentLanguage: String {
        didSet {
            UserDefaults.standard.set(currentLanguage, forKey: userDefaultsKey)
            NotificationCenter.default.post(name: Notification.Name("AppLanguageDidChangeNotification"), object: currentLanguage)
        }
    }
    
    private init() {
        if let saved = UserDefaults.standard.string(forKey: userDefaultsKey) {
            self.currentLanguage = saved
        } else {
            let preferred = Locale.current.language.languageCode?.identifier.lowercased() ?? "en"
            if LanguageManager.supportedLanguages.contains(where: { $0.code == preferred }) {
                self.currentLanguage = preferred
            } else {
                self.currentLanguage = "en"
            }
        }
    }
    
    public var currentOption: AppLanguageOption {
        LanguageManager.supportedLanguages.first(where: { $0.code == currentLanguage }) ?? LanguageManager.supportedLanguages[0]
    }
    
    public func setLanguage(_ code: String) {
        withAnimation(.easeInOut(duration: 0.25)) {
            self.currentLanguage = code
        }
    }
    
    // Complete 5-language dictionary for RideConnect iOS
    private static let translations: [String: [String: String]] = [
        // ─── Common / Actions ───
        "btn_continue": ["en": "CONTINUE", "de": "WEITER", "fr": "CONTINUER", "it": "CONTINUA", "es": "CONTINUAR"],
        "btn_get_started": ["en": "GET STARTED", "de": "LOSLEGEN", "fr": "COMMENCER", "it": "INIZIA", "es": "COMENZAR"],
        "btn_skip": ["en": "SKIP", "de": "ÜBERSPRINGEN", "fr": "PASSER", "it": "SALTA", "es": "OMITIR"],
        "btn_next": ["en": "NEXT", "de": "WEITER", "fr": "SUIVANT", "it": "AVANTI", "es": "SIGUIENTE"],
        "btn_back": ["en": "BACK", "de": "ZURÜCK", "fr": "RETOUR", "it": "INDIETRO", "es": "ATRÁS"],
        "btn_done": ["en": "DONE", "de": "FERTIG", "fr": "TERMINÉ", "it": "FATTO", "es": "HECHO"],
        "btn_cancel": ["en": "CANCEL", "de": "ABBRECHEN", "fr": "ANNULER", "it": "ANNULLA", "es": "CANCELAR"],
        "btn_select": ["en": "SELECT", "de": "AUSWÄHLEN", "fr": "SÉLECTIONNER", "it": "SELEZIONA", "es": "SELECCIONAR"],
        "btn_save": ["en": "SAVE", "de": "SPEICHERN", "fr": "ENREGISTRER", "it": "SALVA", "es": "GUARDAR"],
        "btn_finish": ["en": "FINISH", "de": "ABSCHLIESSEN", "fr": "TERMINER", "it": "TERMINA", "es": "FINALIZAR"],
        "btn_close": ["en": "CLOSE", "de": "SCHLIESSEN", "fr": "FERMER", "it": "CHIUDI", "es": "CERRAR"],
        "btn_delete": ["en": "DELETE", "de": "LÖSCHEN", "fr": "SUPPRIMER", "it": "ELIMINA", "es": "ELIMINAR"],
        "btn_edit": ["en": "EDIT", "de": "BEARBEITEN", "fr": "MODIFIER", "it": "MODIFICA", "es": "EDITAR"],
        "btn_add": ["en": "ADD", "de": "HINZUFÜGEN", "fr": "AJOUTER", "it": "AGGIUNGI", "es": "AÑADIR"],
        "btn_retry": ["en": "RETRY", "de": "WIEDERHOLEN", "fr": "RÉESSAYER", "it": "RIPROVA", "es": "REINTENTAR"],
        "btn_refresh": ["en": "REFRESH", "de": "AKTUALISIEREN", "fr": "ACTUALISER", "it": "AGGIORNA", "es": "ACTUALIZAR"],
        "btn_dismiss": ["en": "DISMISS", "de": "SCHLIESSEN", "fr": "IGNORER", "it": "IGNORA", "es": "DESCARTAR"],
        "btn_clear": ["en": "CLEAR", "de": "LÖSCHEN", "fr": "EFFACER", "it": "CANCELLA", "es": "BORRAR"],
        "btn_clear_all": ["en": "CLEAR ALL", "de": "ALLES LÖSCHEN", "fr": "TOUT EFFACER", "it": "CANCELLA TUTTO", "es": "BORRAR TODO"],
        "btn_swap": ["en": "SWAP", "de": "TAUSCHEN", "fr": "INVERSER", "it": "SCAMBIA", "es": "CAMBIAR"],
        "btn_reset": ["en": "RESET", "de": "ZURÜCKSETZEN", "fr": "RÉINITIALISER", "it": "REIMPOSTA", "es": "RESTABLECER"],
        "btn_copy": ["en": "COPY", "de": "KOPIEREN", "fr": "COPIER", "it": "COPIA", "es": "COPIAR"],
        "btn_copied": ["en": "COPIED", "de": "KOPIERT", "fr": "COPIÉ", "it": "COPIATO", "es": "COPIADO"],
        "btn_share": ["en": "SHARE", "de": "TEILEN", "fr": "PARTAGER", "it": "CONDIVIDI", "es": "COMPARTIR"],
        "btn_test": ["en": "TEST", "de": "TESTEN", "fr": "TESTER", "it": "TEST", "es": "PROBAR"],
        "btn_scan": ["en": "SCAN", "de": "SCANNEN", "fr": "SCANNER", "it": "SCANSIONA", "es": "ESCANEAR"],
        "btn_paste": ["en": "PASTE", "de": "EINFÜGEN", "fr": "COLLER", "it": "INCOLLA", "es": "PEGAR"],
        "btn_reroute": ["en": "REROUTE", "de": "NEU BERECHNEN", "fr": "RECALCULER", "it": "RICALCOLA", "es": "RECALCULAR"],
        "ready_to_race": ["en": "READY TO RACE", "de": "READY TO RACE", "fr": "READY TO RACE", "it": "READY TO RACE", "es": "READY TO RACE"],

        // ─── Tabs ───
        "tab_dash": ["en": "DASH", "de": "DASHBOARD", "fr": "BORD", "it": "DASH", "es": "PANEL"],
        "tab_nav": ["en": "NAV", "de": "NAV", "fr": "NAV", "it": "NAV", "es": "NAV"],
        "tab_rides": ["en": "RIDES", "de": "FAHRTEN", "fr": "TRAJETS", "it": "VIAGGI", "es": "VIAJES"],
        "tab_fuel": ["en": "FUEL", "de": "TANKEN", "fr": "CARBURANT", "it": "CARBURANTE", "es": "COMBUSTIBLE"],
        "tab_settings": ["en": "SETTINGS", "de": "EINSTELLUNGEN", "fr": "RÉGLAGES", "it": "IMPOSTAZIONI", "es": "AJUSTES"],

        // ─── FTUE Guided Tour ───
        "ftue_step_prefix": ["en": "STEP", "de": "SCHRITT", "fr": "ÉTAPE", "it": "PASSO", "es": "PASO"],
        "ftue_step_of": ["en": "OF", "de": "VON", "fr": "SUR", "it": "DI", "es": "DE"],
        "ftue_skip_tour": ["en": "SKIP TOUR", "de": "TOUR ÜBERSPRINGEN", "fr": "PASSER LA VISITE", "it": "SALTA TOUR", "es": "OMITIR TOUR"],
        "ftue_step1_title": ["en": "DESTINATION & ROUTE SEARCH", "de": "ZIEL- & ROUTENSUCHE", "fr": "RECHERCHE DE DESTINATION ET D'ITINÉRAIRE", "it": "RICERCA DESTINAZIONE E PERCORSO", "es": "BÚSQUEDA DE DESTINO Y RUTA"],
        "ftue_step1_desc": ["en": "Search any destination, address, or POI to calculate fast motorcycle routes with real-time turn guidance.", "de": "Suchen Sie nach Zielen, Adressen oder POIs für schnelle Motorradrouten mit Live-Abbiegehinweisen.", "fr": "Recherchez n'importe quelle destination pour calculer des itinéraires moto avec guidage en temps réel.", "it": "Cerca qualsiasi destinazione, indirizzo o POI per calcolare percorsi moto veloci con indicazioni in tempo reale.", "es": "Busca cualquier destino, dirección o POI para calcular rutas rápidas con indicaciones en tiempo real."],
        "ftue_step1_hint": ["en": "Tap the search bar to test destination entry", "de": "Tippen Sie auf die Suchleiste, um ein Ziel einzugeben", "fr": "Appuyez sur la barre de recherche pour tester la saisie", "it": "Tocca la barra di ricerca per inserire la destinazione", "es": "Toca la barra de búsqueda para probar el destino"],
        
        "ftue_step2_title": ["en": "LIVE SQUAD TRACKING", "de": "LIVE SQUAD RADAR", "fr": "SUIVI DE GROUPE EN DIRECT", "it": "TRACCIAMENTO SQUAD LIVE", "es": "RADAR DE GRUPO EN VIVO"],
        "ftue_step2_desc": ["en": "Ride together in real-time. Scan QR codes or enter a squad code to track buddies on map with live speed badges & straggler alerts.", "de": "Fahren Sie in der Gruppe. Scannen Sie QR-Codes oder geben Sie den Code ein, um Freunde live auf der Karte mit Speed-Badges zu verfolgen.", "fr": "Roulez ensemble en temps réel. Scannez un QR code ou entrez un code de groupe pour suivre vos amis avec alertes.", "it": "Viaggia in gruppo in tempo reale. Scansiona i codici QR o inserisci un codice per seguire gli amici con badge di velocità.", "es": "Viaja en grupo en tiempo real. Escanea códigos QR o introduce un código para seguir a tus compañeros en el mapa."],
        "ftue_step2_hint": ["en": "Tap the Squad Beacon button to open radar", "de": "Tippen Sie auf das Squad-Symbol, um das Radar zu öffnen", "fr": "Appuyez sur le bouton Squad pour ouvrir le radar", "it": "Tocca il pulsante Squad Beacon per aprire il radar", "es": "Toca el botón Squad para abrir el radar"],
        
        "ftue_step3_title": ["en": "MAP CAMERA PERSPECTIVES", "de": "KARTENPERSPEKTIVEN", "fr": "PERSPECTIVES DE LA CARTE", "it": "PROSPETTIVE DELLA MAPPA", "es": "PERSPECTIVAS DEL MAPA"],
        "ftue_step3_desc": ["en": "Quickly toggle camera viewports between North-Up overview, dynamic heading motorcycle chase, and 3D terrain tilt.", "de": "Wechseln Sie die Kameraansicht zwischen Nordausrichtung, dynamischer Fahrtrichtungsverfolgung und 3D-Geländeneigung.", "fr": "Basculez entre vue Nord en haut, poursuite dynamique et inclinaison 3D.", "it": "Alterna le viste della mappa tra Nord in alto, inseguimento dinamico e inclinazione 3D.", "es": "Alterna la vista del mapa entre Norte arriba, seguimiento dinámico e inclinación 3D."],
        "ftue_step3_hint": ["en": "Tap to cycle camera perspectives", "de": "Tippen, um die Kameraperspektive zu wechseln", "fr": "Appuyez pour changer de perspective", "it": "Tocca per scorrere le prospettive", "es": "Toca para alternar las perspectivas de cámara"],
        
        "ftue_step4_title": ["en": "RIDES & GPX TRAILS", "de": "FAHRTEN & GPX-ROUTEN", "fr": "TRAJETS ET PISTES GPX", "it": "VIAGGI E TRACCE GPX", "es": "VIAJES Y RUTAS GPX"],
        "ftue_step4_desc": ["en": "Access automatic trip recordings, export/import GPX tracks, and compete on riding segment leaderboards.", "de": "Zugriff auf automatische Fahrtaufzeichnungen, GPX-Import/Export und Ranglisten für Segmente.", "fr": "Accédez aux enregistrements de trajets, importez/exportez des traces GPX et découvrez les classements.", "it": "Accedi alle registrazioni dei viaggi, importa/esporta tracce GPX e scala le classifiche dei segmenti.", "es": "Accede a grabaciones automáticas, importa/exporta tracks GPX y compite en las tablas de clasificación."],
        "ftue_step4_hint": ["en": "Tap the RIDES tab in the bottom bar", "de": "Tippen Sie auf FAHRTEN in der Menüleiste", "fr": "Appuyez sur TRAJETS dans la barre inférieure", "it": "Tocca la scheda VIAGGI nella barra inferiore", "es": "Toca la pestaña VIAJES en la barra inferior"],
        
        "ftue_step5_title": ["en": "KTM BLUETOOTH & TFT MIRROR", "de": "KTM BLUETOOTH & TFT-SPIEGELUNG", "fr": "BLUETOOTH KTM ET MIROIR TFT", "it": "BLUETOOTH KTM E DISPLAY TFT", "es": "BLUETOOTH KTM Y ESPEJO TFT"],
        "ftue_step5_desc": ["en": "Pair your KTM motorcycle over BLE to mirror turn-by-turn navigation arrows directly onto your bike's TFT dashboard screen.", "de": "Koppeln Sie Ihr KTM-Motorrad über BLE, um Abbiegepfeile direkt auf das TFT-Dashboard Ihres Bikes zu übertragen.", "fr": "Couplez votre moto KTM en BLE pour afficher les flèches de guidage directement sur l'écran TFT.", "it": "Associa la tua moto KTM via BLE per specchiare le frecce di navigazione direttamente sul cruscotto TFT.", "es": "Vincula tu moto KTM por BLE para reflejar las flechas de navegación directamente en la pantalla TFT."],
        "ftue_step5_hint": ["en": "Tap DASH to complete your guided tour", "de": "Tippen Sie auf DASHBOARD, um die Tour abzuschließen", "fr": "Appuyez sur BORD pour terminer la visite", "it": "Tocca DASH per completare il tour", "es": "Toca PANEL para completar la visita guiada"],

        // ─── Settings & FAQ ───
        "settings_title": ["en": "SETTINGS", "de": "EINSTELLUNGEN", "fr": "RÉGLAGES", "it": "IMPOSTAZIONI", "es": "AJUSTES"],
        "settings_sub": ["en": "Configure Bluetooth, units, and companion telemetry.", "de": "Bluetooth, Einheiten und Begleiter-Telemetrie konfigurieren.", "fr": "Configurer le Bluetooth, les unités et la télémétrie.", "it": "Configura Bluetooth, unità e telemetria del veicolo.", "es": "Configurar Bluetooth, unidades y telemetría de acompañamiento."],
        "settings_section_localization": ["en": "LOCALIZATION", "de": "SPRACHE & REGION", "fr": "LANGUE ET RÉGION", "it": "LINGUA E REGIONE", "es": "IDIOMA Y REGIÓN"],
        "settings_language_title": ["en": "App Language", "de": "App-Sprache", "fr": "Langue de l'application", "it": "Lingua dell'app", "es": "Idioma de la aplicación"],
        "settings_language_sub": ["en": "Change interface language", "de": "Benutzeroberflächensprache ändern", "fr": "Changer la langue de l'interface", "it": "Cambia la lingua dell'interfaccia", "es": "Cambiar el idioma de la interfaz"],
        "settings_select_lang_dialog": ["en": "SELECT APP LANGUAGE", "de": "SPRACHE AUSWÄHLEN", "fr": "SÉLECTIONNER LA LANGUE", "it": "SELEZIONA LINGUA", "es": "SELECCIONAR IDIOMA"],
        "settings_section_bluetooth": ["en": "BLUETOOTH", "de": "BLUETOOTH", "fr": "BLUETOOTH", "it": "BLUETOOTH", "es": "BLUETOOTH"],
        "settings_auto_reconnect": ["en": "Auto Reconnect", "de": "Autom. Wiederverbindung", "fr": "Reconnexion auto", "it": "Riconnessione automatica", "es": "Reconexión automática"],
        "settings_auto_reconnect_sub": ["en": "Automatically reconnect to known KTM bikes", "de": "Automatisch mit bekannten KTM-Bikes verbinden", "fr": "Se reconnecter automatiquement aux motos KTM connues", "it": "Riconnetti automaticamente alle moto KTM note", "es": "Reconectar automáticamente a motos KTM conocidas"],
        "settings_section_navigation": ["en": "NAVIGATION", "de": "NAVIGATION", "fr": "NAVIGATION", "it": "NAVIGAZIONE", "es": "NAVEGACIÓN"],
        "settings_voice_guidance": ["en": "Voice Guidance", "de": "Sprachführung", "fr": "Guidage vocal", "it": "Guida vocale", "es": "Guía por voz"],
        "settings_voice_guidance_on": ["en": "Spoken turn instructions over Bluetooth", "de": "Gesprochene Abbiegeanweisungen über Bluetooth", "fr": "Instructions vocales via Bluetooth", "it": "Istruzioni vocali di svolta via Bluetooth", "es": "Instrucciones de voz paso a paso por Bluetooth"],
        "settings_voice_guidance_off": ["en": "Voice guidance muted", "de": "Sprachführung stummgeschaltet", "fr": "Guidage vocal désactivé", "it": "Guida vocale disattivata", "es": "Guía por voz silenciada"],
        "settings_map_dark_mode": ["en": "Map Dark Mode", "de": "Karten-Dunkelmodus", "fr": "Mode sombre de la carte", "it": "Modalità scura mappa", "es": "Modo oscuro del mapa"],
        "settings_map_dark_on": ["en": "Dark theme for high contrast night riding", "de": "Dunkles Design für blendfreie Nachtfahrten", "fr": "Thème sombre pour conduite de nuit", "it": "Tema scuro ad alto contrasto per la guida notturna", "es": "Tema oscuro para conducción nocturna de alto contraste"],
        "settings_map_dark_off": ["en": "Light map theme", "de": "Helles Kartendesign", "fr": "Thème de carte clair", "it": "Tema mappa chiaro", "es": "Tema de mapa claro"],
        "settings_metric_units": ["en": "Metric Units", "de": "Metrische Einheiten", "fr": "Unités métriques", "it": "Unità metriche", "es": "Unidades métricas"],
        "settings_metric_on": ["en": "Using kilometers/meters/°C", "de": "Verwendet Kilometer/Meter/°C", "fr": "Utilise kilomètres/mètres/°C", "it": "Usa chilometri/metri/°C", "es": "Usa kilómetros/metros/°C"],
        "settings_metric_off": ["en": "Using miles/feet/°F", "de": "Verwendet Meilen/Fuß/°F", "fr": "Utilise miles/pieds/°F", "it": "Usa miglia/piedi/°F", "es": "Usa millas/pies/°F"],
        "settings_section_motorcycle": ["en": "MOTORCYCLE", "de": "MOTORRAD", "fr": "MOTO", "it": "MOTO", "es": "MOTOCICLETA"],
        "settings_select_bike_dialog": ["en": "SELECT MOTORCYCLE", "de": "MOTORRAD AUSWÄHLEN", "fr": "SÉLECTIONNER LA MOTO", "it": "SELEZIONA MOTO", "es": "SELECCIONAR MOTOCICLETA"],
        "settings_clear_parked": ["en": "Clear Last Parked Location", "de": "Letzten Parkstandort löschen", "fr": "Effacer le dernier stationnement", "it": "Cancella ultima posizione parcheggio", "es": "Borrar última ubicación aparcada"],
        "settings_section_about": ["en": "ABOUT", "de": "ÜBER DIE APP", "fr": "À PROPOS", "it": "INFORMAZIONI", "es": "ACERCA DE"],
        "settings_guided_tour": ["en": "Interactive Guided Tour", "de": "Interaktive Tour", "fr": "Visite guidée interactive", "it": "Tour guidato interattivo", "es": "Tour interactivo guiado"],
        "settings_guided_tour_sub": ["en": "Restart interactive spotlight walkthrough", "de": "Interaktive Spotlight-Tour neu starten", "fr": "Redémarrer la visite guidée", "it": "Riavvia il tour interattivo", "es": "Reiniciar la visita interactiva"],
        "settings_setup_guide_title": ["en": "Setup Guide", "de": "Einrichtungs-Assistent", "fr": "Guide de configuration", "it": "Guida alla configurazione", "es": "Guía de configuración"],
        "settings_setup_guide_sub": ["en": "4-step minimal iOS setup walkthrough", "de": "4-Schritte-Anleitung für iOS", "fr": "Guide de configuration rapide iOS en 4 étapes", "it": "Configurazione rapida iOS in 4 passaggi", "es": "Guía rápida de configuración de iOS en 4 pasos"],
        "settings_help_support": ["en": "Help & Support", "de": "Hilfe & Support", "fr": "Aide et support", "it": "Aiuto e supporto", "es": "Ayuda y soporte"],
        "settings_help_support_sub": ["en": "FAQ and troubleshooting details", "de": "FAQ und Fehlerbehebung", "fr": "FAQ et dépannage", "it": "FAQ e risoluzione problemi", "es": "Preguntas frecuentes y solución de problemas"],
        "settings_section_dev": ["en": "DEVELOPER MODE", "de": "ENTWICKLERMODUS", "fr": "MODE DÉVELOPPEUR", "it": "MODALITÀ SVILUPPATORE", "es": "MODO DESARROLLADOR"],
        "settings_nav_sim_title": ["en": "Navigation Simulator", "de": "Navigations-Simulator", "fr": "Simulateur de navigation", "it": "Simulatore di navigazione", "es": "Simulador de navegación"],
        "settings_nav_sim_on": ["en": "Simulates GPS movement along route for testing", "de": "Simuliert GPS-Fahrt entlang der Route zu Testzwecken", "fr": "Simule les déplacements GPS pour les tests", "it": "Simula il movimento GPS lungo il percorso per i test", "es": "Simula el movimiento GPS a lo largo de la ruta para pruebas"],
        "settings_nav_sim_off": ["en": "OFF (Real GPS navigation enabled)", "de": "AUS (Echte GPS-Navigation aktiviert)", "fr": "DÉSACTIVÉ (Navigation GPS réelle activée)", "it": "DISATTIVATO (Navigazione GPS reale attiva)", "es": "DESACTIVADO (Navegación GPS real activada)"],
        "settings_checking_updates": ["en": "Checking for updates...", "de": "Suche nach Updates...", "fr": "Recherche de mises à jour...", "it": "Controllo aggiornamenti...", "es": "Buscando actualizaciones..."],
        "settings_update_dialog_title": ["en": "Software Update", "de": "Software-Update", "fr": "Mise à jour logicielle", "it": "Aggiornamento software", "es": "Actualización de software"],
        "settings_update_latest": ["en": "App is up to date (v1.0.0)", "de": "App ist auf dem neuesten Stand (v1.0.0)", "fr": "L'application est à jour (v1.0.0)", "it": "L'app è aggiornata (v1.0.0)", "es": "La aplicación está actualizada (v1.0.0)"],
        "settings_clear_keys_title": ["en": "Clear BLE Keys", "de": "BLE-Kopplungsschlüssel löschen", "fr": "Effacer les clés BLE", "it": "Cancella chiavi BLE", "es": "Borrar claves BLE"],
        "settings_clear_keys_msg": ["en": "Are you sure you want to clear stored pairing keys? You will need to pair with your KTM dashboard again.", "de": "Möchten Sie die gespeicherten Kopplungsschlüssel wirklich löschen? Sie müssen sich erneut mit Ihrem KTM-Dashboard koppeln.", "fr": "Voulez-vous vraiment effacer les clés d'association stockées ? Vous devrez vous réassocier à votre tableau de bord KTM.", "it": "Sei sicuro di voler cancellare le chiavi di associazione salvate? Dovrai ripetere l'associazione con il cruscotto KTM.", "es": "¿Estás seguro de que deseas borrar las claves de emparejamiento guardadas? Deberás emparejarte nuevamente con tu pantalla KTM."],
        "settings_clear_keys_btn": ["en": "Clear", "de": "Löschen", "fr": "Effacer", "it": "Cancella", "es": "Borrar"],

        // FAQ Dialog
        "faq_title": ["en": "FAQ & TROUBLESHOOTING", "de": "FAQ & FEHLERBEHEBUNG", "fr": "FAQ ET DÉPANNAGE", "it": "FAQ E RISOLUZIONE PROBLEMI", "es": "PREGUNTAS FRECUENTES Y AYUDA"],
        "faq_q1": ["en": "Bike doesn't connect?", "de": "Motorrad verbindet sich nicht?", "fr": "La moto ne se connecte pas ?", "it": "La moto non si connette?", "es": "¿La moto no se conecta?"],
        "faq_a1": ["en": "Ensure your dashboard is on and Bluetooth is enabled on your phone. If connection issues persist, try 'Clear Persisted BLE Keys' to reset.", "de": "Stellen Sie sicher, dass Zündung und Dashboard eingeschaltet sind und Bluetooth am Telefon aktiv ist. Falls Probleme bestehen, nutzen Sie 'BLE-Kopplungsschlüssel löschen'.", "fr": "Assurez-vous que le contact est allumé et que le Bluetooth est actif. Si le problème persiste, réinitialisez les clés BLE.", "it": "Assicurati che il quadro sia acceso e che il Bluetooth sia attivo. Se il problema persiste, prova a cancellare le chiavi BLE.", "es": "Asegúrate de que el contacto esté encendido y el Bluetooth activado. Si el problema persiste, prueba a borrar las claves BLE."],
        "faq_q2": ["en": "No navigation instructions?", "de": "Keine Navigationshinweise auf dem Display?", "fr": "Aucune indication de navigation ?", "it": "Nessuna indicazione di navigazione?", "es": "¿No aparecen indicaciones de navegación?"],
        "faq_a2": ["en": "Ensure destination navigation is started on the Navigation screen and KTM companion app is connected.", "de": "Stellen Sie sicher, dass die Zielführung im Navigations-Tab gestartet wurde und die KTM-App aktiv verbunden ist.", "fr": "Vérifiez que la navigation est bien lancée dans l'application et que la connexion avec la moto est active.", "it": "Verifica che la navigazione verso una destinazione sia stata avviata e che l'app KTM sia connessa.", "es": "Asegúrate de que la navegación hacia un destino haya comenzado en la app y la moto esté conectada."],
        "faq_q3": ["en": "Compass values are wrong?", "de": "Kompasswerte ungenau?", "fr": "Valeurs de boussole incorrectes ?", "it": "Valori della bussola errati?", "es": "¿Los valores de la brújula son incorrectos?"],
        "faq_a3": ["en": "Calibrate your phone compass sensor by rotating your device in a figure-8 shape.", "de": "Kalibrieren Sie den Kompass-Sensor Ihres Telefons, indem Sie das Gerät in Form einer liegenden Acht (∞) bewegen.", "fr": "Calibrez la boussole de votre téléphone en effectuant un mouvement en forme de 8.", "it": "Calibra il sensore della bussola del telefono ruotando il dispositivo disegnando un 8 nell'aria.", "es": "Calibra la brújula de tu teléfono moviendo el dispositivo dibujando un ocho (8) en el aire."],

        // ─── BLE Connectivity & Pairing Screen ───
        "ble_title": ["en": "BLE CONNECTIVITY", "de": "BLE KONNEKTIVITÄT", "fr": "CONNECTIVITÉ BLE", "it": "CONNETTIVITÀ BLE", "es": "CONECTIVIDAD BLE"],
        "ble_sub": ["en": "Connect your iPhone with the KTM TFT dashboard.", "de": "Verbinden Sie Ihr iPhone mit dem KTM TFT-Dashboard.", "fr": "Connectez votre iPhone à l'écran TFT KTM.", "it": "Connetti il tuo iPhone al cruscotto TFT KTM.", "es": "Conecta tu iPhone con el panel de instrumentos TFT KTM."],
        "ble_turned_off_title": ["en": "BLUETOOTH IS TURNED OFF", "de": "BLUETOOTH IST AUSGESCHALTET", "fr": "LE BLUETOOTH EST DÉSACTIVÉ", "it": "IL BLUETOOTH È DISATTIVATO", "es": "EL BLUETOOTH ESTÁ APAGADO"],
        "ble_turned_off_desc": ["en": "Please turn on Bluetooth in iOS Control Center or Settings to discover and connect your KTM motorcycle screen.", "de": "Bitte aktivieren Sie Bluetooth im iOS Kontrollzentrum oder in den Einstellungen, um Ihr KTM-Display zu finden und zu verbinden.", "fr": "Veuillez activer le Bluetooth dans le Centre de contrôle ou les Réglages iOS pour détecter l'écran KTM.", "it": "Attiva il Bluetooth nel Centro di Controllo o nelle Impostazioni iOS per rilevare il display KTM.", "es": "Activa el Bluetooth en el Centro de control o en Ajustes de iOS para detectar y conectar tu pantalla KTM."],
        "ble_active_state": ["en": "Active Connection State", "de": "Aktiver Verbindungsstatus", "fr": "État de connexion actif", "it": "Stato connessione attivo", "es": "Estado de conexión activo"],
        "ble_disconnect_btn": ["en": "DISCONNECT FROM DASHBOARD", "de": "VOM DASHBOARD TRENNEN", "fr": "DÉCONNECTER DU TABLEAU DE BORD", "it": "DISCONNETTI DAL CRUSCOTTO", "es": "DESCONECTAR DEL PANEL"],
        "ble_start_scan_btn": ["en": "START SCANNING FOR DEVICE", "de": "SUCHE NACH MOTORRAD STARTEN", "fr": "LANCER LA RECHERCHE", "it": "AVVIA SCANSIONE DISPOSITIVO", "es": "INICIAR BÚSQUEDA DE DISPOSITIVO"],
        "ble_stop_scan_btn": ["en": "STOP SCANNING", "de": "SUCHE STOPPEN", "fr": "ARRÊTER LA RECHERCHE", "it": "INTERROMPI SCANSIONE", "es": "DETENER BÚSQUEDA"],
        "ble_discovered_devices": ["en": "DISCOVERED DEVICES", "de": "GEFUNDENE GERÄTE", "fr": "APPAREILS DÉTECTÉS", "it": "DISPOSITIVI RILEVATI", "es": "DISPOSITIVOS DETECTADOS"],
        "ble_scanning_title": ["en": "Scanning for KTM screens...", "de": "Suche nach KTM-Displays...", "fr": "Recherche d'écrans KTM...", "it": "Ricerca display KTM...", "es": "Buscando pantallas KTM..."],
        "ble_scanning_desc": ["en": "Bring your iPhone close to your KTM TFT dashboard with Bluetooth turned on.", "de": "Bringen Sie Ihr iPhone bei eingeschaltetem Bluetooth in die Nähe des KTM-Dashboards.", "fr": "Approchez votre iPhone de l'écran TFT KTM avec le Bluetooth activé.", "it": "Avvicina l'iPhone al cruscotto TFT KTM con il Bluetooth attivo.", "es": "Acerca tu iPhone a la pantalla TFT KTM con el Bluetooth encendido."],
        "ble_no_scan_title": ["en": "No scan active", "de": "Keine Suche aktiv", "fr": "Aucune recherche active", "it": "Nessuna scansione attiva", "es": "Sin búsqueda activa"],
        "ble_no_scan_desc": ["en": "Tap the start scanning button above to search for nearby motorcycle screens.", "de": "Tippen Sie oben auf 'Suche starten', um nach Motorraddisplays in der Nähe zu suchen.", "fr": "Appuyez sur le bouton ci-dessus pour rechercher les écrans de moto à proximité.", "it": "Tocca il pulsante sopra per cercare i display nelle vicinanze.", "es": "Toca el botón de arriba para buscar pantallas de moto cercanas."],
        "ble_connect_btn": ["en": "CONNECT", "de": "VERBINDEN", "fr": "CONNECTER", "it": "CONNETTI", "es": "CONECTAR"],
        "ble_close_btn": ["en": "Close", "de": "Schließen", "fr": "Fermer", "it": "Chiudi", "es": "Cerrar"],

        // Handlebar Pairing Guidance
        "handlebar_tag": ["en": "TFT DASHBOARD PAIRING", "de": "TFT-DASHBOARD KOPPLUNG", "fr": "ASSOCIATION TABLEAU DE BORD TFT", "it": "ASSOCIAZIONE CRUSCOTTO TFT", "es": "VINCULACIÓN DE PANTALLA TFT"],
        "handlebar_title": ["en": "Accept Handlebar Popup", "de": "Lenkerschalter-Anfrage bestätigen", "fr": "Accepter sur le commodo", "it": "Accetta richiesta dal manubrio", "es": "Aceptar aviso en el manillar"],
        "handlebar_desc": ["en": "Navigate to Bluetooth. When prompted \"Do you want to register a new KTM app?\", press the RIGHT arrow button to confirm.", "de": "Gehen Sie ins Bluetooth-Menü des Motorrads. Wenn die Meldung \"Do you want to register a new KTM app?\" erscheint, drücken Sie die RECHTS-Taste am Lenkerschalter.", "fr": "Naviguez vers Bluetooth. Lorsque le message apparaît, appuyez sur la flèche DROITE du commodo pour confirmer.", "it": "Accedi al menu Bluetooth. Quando richiesto \"Do you want to register a new KTM app?\", premi la freccia DESTRA sul manubrio.", "es": "Ve a Bluetooth. Cuando aparezca \"Do you want to register a new KTM app?\", presiona el botón DERECHO del manillar para confirmar."],
        "handlebar_warning": ["en": "If you don't press the RIGHT arrow button on your handlebar switchcube, the bike will reject the connection.", "de": "Wenn Sie die RECHTS-Taste am Lenkerschalter nicht drücken, wird die Verbindung vom Motorrad abgewiesen.", "fr": "Si vous n'appuyez pas sur la flèche DROITE du commodo, la moto rejettera la connexion.", "it": "Se non premi la freccia DESTRA sul comando al manubrio, la moto rifiuterà la connessione.", "es": "Si no presionas el botón de flecha DERECHA en la piña del manillar, la moto rechazará la conexión."],
        "handlebar_connect_btn": ["en": "CONNECT TO BIKE", "de": "MIT MOTORRAD VERBINDEN", "fr": "CONNECTER À LA MOTO", "it": "CONNETTI ALLA MOTO", "es": "CONECTAR A LA MOTO"],

        // ─── Navigation Tab & Route Planner ───
        "nav_route_planner": ["en": "ROUTE PLANNER", "de": "ROUTENPLANER", "fr": "PLANIFICATEUR D'ITINÉRAIRE", "it": "PIANIFICATORE PERCORSO", "es": "PLANIFICADOR DE RUTA"],
        "nav_close_planner": ["en": "CLOSE", "de": "SCHLIESSEN", "fr": "FERMER", "it": "CHIUDI", "es": "CERRAR"],
        "nav_current_location": ["en": "Current Location", "de": "Aktueller Standort", "fr": "Position actuelle", "it": "Posizione attuale", "es": "Ubicación actual"],
        "nav_reset_gps": ["en": "RESET GPS", "de": "GPS ZURÜCKSETZEN", "fr": "RÉINIT. GPS", "it": "REIMPOSTA GPS", "es": "REINICIAR GPS"],
        "nav_swap": ["en": "SWAP", "de": "TAUSCHEN", "fr": "INVERSER", "it": "SCAMBIA", "es": "CAMBIAR"],
        "nav_search_placeholder": ["en": "Search destination or drop pin...", "de": "Ziel suchen oder Stecknadel setzen...", "fr": "Rechercher destination ou placer un point...", "it": "Cerca destinazione o inserisci spillo...", "es": "Buscar destino o colocar chincheta..."],
        "nav_recent_searches": ["en": "RECENT SEARCHES", "de": "LETZTE SUCHEN", "fr": "RECHERCHES RÉCENTES", "it": "RICERCHE RECENTI", "es": "BÚSQUEDAS RECIENTES"],
        "nav_drag_pin_hint": ["en": "DRAG MAP TO POSITION PIN", "de": "KARTE ZIEHEN ZUR PIN-PLATZIERUNG", "fr": "GLISSER LA CARTE POUR PLACER LE POINT", "it": "TRASCINA LA MAPPA PER POSIZIONARE LO SPINOTTO", "es": "ARRASTRA EL MAPA PARA COLOCAR EL PIN"],
        "nav_set_start_pin": ["en": "SET START LOCATION", "de": "STARTPUNKT FESTLEGEN", "fr": "DÉFINIR LE POINT DE DÉPART", "it": "IMPOSTA PUNTO DI PARTENZA", "es": "ESTABLECER PUNTO DE SALIDA"],
        "nav_set_dest_pin": ["en": "SET DESTINATION PIN", "de": "ZIELPUNKT FESTLEGEN", "fr": "DÉFINIR LE POINT DE DESTINATION", "it": "IMPOSTA PUNTO DI ARRIVO", "es": "ESTABLECER DESTINO"],
        "nav_pin_instruction": ["en": "Pan the map to position the center pin, then confirm", "de": "Verschieben Sie die Karte und bestätigen Sie die Position", "fr": "Déplacez la carte pour positionner le repère, puis confirmez", "it": "Sposta la mappa per posizionare lo spillo al centro e conferma", "es": "Mueve el mapa para centrar el pin y luego confirma"],
        "nav_confirm_start": ["en": "CONFIRM START POINT", "de": "STARTPUNKT BESTÄTIGEN", "fr": "CONFIRMER LE DÉPART", "it": "CONFERMA PARTENZA", "es": "CONFIRMAR SALIDA"],
        "nav_confirm_dest": ["en": "CONFIRM DESTINATION", "de": "ZIEL BESTÄTIGEN", "fr": "CONFIRMER LA DESTINATION", "it": "CONFERMA DESTINAZIONE", "es": "CONFIRMAR DESTINO"],
        "nav_pinned_start": ["en": "Pinned Start Point", "de": "Gewählter Startpunkt", "fr": "Point de départ fixé", "it": "Punto di partenza fissato", "es": "Punto de salida marcado"],
        "nav_pinned_dest": ["en": "Pinned Destination", "de": "Gewählter Zielort", "fr": "Destination fixée", "it": "Destinazione fissata", "es": "Destino marcado"],
        "nav_calc_route": ["en": "CALCULATING MOTORCYCLE ROUTE...", "de": "MOTORRADROUTE WIRD BERECHNET...", "fr": "CALCUL DE L'ITINÉRAIRE MOTO...", "it": "CALCOLO PERCORSO MOTO...", "es": "CALCULANDO RUTA DE MOTO..."],
        "nav_target_dest": ["en": "Target Destination", "de": "Zielort", "fr": "Destination cible", "it": "Destinazione", "es": "Destino objetivo"],
        "nav_start_navigation": ["en": "START NAVIGATION", "de": "NAVIGATION STARTEN", "fr": "DÉMARRER LA NAVIGATION", "it": "AVVIA NAVIGAZIONE", "es": "INICIAR NAVEGACIÓN"],
        "nav_navigate_dest": ["en": "NAVIGATE TO DESTINATION", "de": "ZUM ZIEL NAVIGIEREN", "fr": "NAVIGUER VERS LA DESTINATION", "it": "NAVIGA VERSO DESTINAZIONE", "es": "NAVEGAR AL DESTINO"],
        "nav_remaining": ["en": "REMAINING", "de": "RESTSTRECKE", "fr": "RESTANT", "it": "RIMANENTE", "es": "RESTANTE"],
        "nav_eta": ["en": "ETA", "de": "ANKUNFT", "fr": "ARRIVÉE", "it": "ARRIVO", "es": "LLEGADA"],
        "nav_speed": ["en": "SPEED", "de": "TEMPO", "fr": "VITESSE", "it": "VELOCITÀ", "es": "VELOCIDAD"],
        "nav_speed_unit": ["en": "km/h", "de": "km/h", "fr": "km/h", "it": "km/h", "es": "km/h"],
        "nav_squad_code_pill": ["en": "SQUAD", "de": "SQUAD", "fr": "SQUAD", "it": "SQUAD", "es": "SQUAD"],
        "nav_riders_count": ["en": "RIDERS", "de": "FAHRER", "fr": "PILOTES", "it": "PILOTI", "es": "PILOTOS"],
        "nav_leader_set_dest": ["en": "LEADER SET DESTINATION", "de": "LEADER HAT ZIEL GEWÄHLT", "fr": "LE LEADER A DÉFINI LE CAP", "it": "IL LEADER HA IMPOSTATO IL CAPO", "es": "EL LÍDER FIJÓ EL DESTINO"],

        // ─── Live Squad & Radar ───
        "squad_title": ["en": "LIVE SQUAD", "de": "LIVE SQUAD", "fr": "LIVE SQUAD", "it": "LIVE SQUAD", "es": "LIVE SQUAD"],
        "squad_ride_title": ["en": "SQUAD RIDE", "de": "SQUAD-FAHRT", "fr": "TRAJET EN GROUPE", "it": "VIAGGIO DI GRUPPO", "es": "RUTA DE GRUPO"],
        "squad_sub_header": ["en": "Group Ride Beacon & Live Radar", "de": "Gruppen-Beacon & Live-Radar", "fr": "Balise de groupe et radar en direct", "it": "Radar di gruppo e localizzatore live", "es": "Baliza de grupo y radar en vivo"],
        "squad_riders_connected": ["en": "RIDERS CONNECTED", "de": "FAHRER VERBUNDEN", "fr": "PILOTES CONNECTÉS", "it": "PILOTI CONNESSI", "es": "PILOTOS CONECTADOS"],
        "squad_rider_connected_single": ["en": "RIDER CONNECTED", "de": "FAHRER VERBUNDEN", "fr": "PILOTE CONNECTÉ", "it": "PILOTA CONNESSO", "es": "PILOTO CONECTADO"],
        "squad_profile_section": ["en": "YOUR RIDER PROFILE", "de": "IHR FAHRERPROFIL", "fr": "VOTRE PROFIL DE PILOTE", "it": "IL TUO PROFILO PILOTA", "es": "TU PERFIL DE PILOTO"],
        "squad_name_compulsory": ["en": "NAME COMPULSORY", "de": "NAME ERFORDERLICH", "fr": "NOM OBLIGATOIRE", "it": "NOME OBBLIGATORIO", "es": "NOMBRE OBLIGATORIO"],
        "squad_display_name_label": ["en": "Display Name *", "de": "Anzeigename *", "fr": "Nom d'affichage *", "it": "Nome visualizzato *", "es": "Nombre visible *"],
        "squad_your_name_placeholder": ["en": "Your Name", "de": "Ihr Name", "fr": "Votre nom", "it": "Il tuo nome", "es": "Tu nombre"],
        "squad_bike_model_label": ["en": "Bike Model", "de": "Motorradmodell", "fr": "Modèle de moto", "it": "Modello moto", "es": "Modelo de moto"],
        "squad_select_bike_menu": ["en": "Select Bike", "de": "Bike wählen", "fr": "Choisir la moto", "it": "Seleziona moto", "es": "Elegir moto"],
        "squad_marker_color_label": ["en": "Radar Marker Color", "de": "Radar-Markierungsfarbe", "fr": "Couleur du marqueur radar", "it": "Colore indicatore radar", "es": "Color del marcador radar"],
        "squad_tab_create": ["en": "CREATE SQUAD", "de": "SQUAD ERSTELLEN", "fr": "CRÉER SQUAD", "it": "CREA SQUAD", "es": "CREAR SQUAD"],
        "squad_tab_join": ["en": "JOIN SQUAD", "de": "SQUAD BEITRETEN", "fr": "REJOINDRE SQUAD", "it": "UNISCITI A SQUAD", "es": "UNIRSE A SQUAD"],
        "squad_ride_name_label": ["en": "Squad Ride Name", "de": "Name der Gruppenfahrt", "fr": "Nom de la sortie en groupe", "it": "Nome del viaggio", "es": "Nombre de la salida"],
        "squad_ride_name_placeholder": ["en": "e.g. KTM Alps Ride", "de": "z.B. KTM Alpenausfahrt", "fr": "ex. Balade KTM", "it": "es. Giro KTM", "es": "ej. Salida KTM"],
        "squad_start_beacon_btn": ["en": "START SQUAD BEACON", "de": "SQUAD-BEACON STARTEN", "fr": "DÉMARRER LA BALISE SQUAD", "it": "AVVIA BEACON SQUAD", "es": "INICIAR BALIZA SQUAD"],
        "squad_name_warning_start": ["en": "ENTER YOUR RIDER NAME ABOVE TO START RIDE", "de": "GEBEN SIE OBEN IHREN FAHRERNAMEN EIN", "fr": "ENTREZ VOTRE NOM DE PILOTE CI-DESSUS", "it": "INSERISCI IL TUO NOME PILOTA IN ALTO", "es": "INTRODUCE TU NOMBRE DE PILOTO ARRIBA"],
        "squad_enter_code_label": ["en": "Enter Squad Code", "de": "Squad-Code eingeben", "fr": "Entrer le code de la Squad", "it": "Inserisci codice Squad", "es": "Introduce código de Squad"],
        "squad_connect_btn": ["en": "CONNECT TO SQUAD", "de": "MIT SQUAD VERBINDEN", "fr": "SE CONNECTER À LA SQUAD", "it": "CONNETTITI ALLA SQUAD", "es": "CONECTAR A LA SQUAD"],
        "squad_name_warning_join": ["en": "ENTER YOUR RIDER NAME ABOVE TO JOIN SQUAD", "de": "GEBEN SIE OBEN IHREN NAMEN EIN, UM BEIZUTRETEN", "fr": "ENTREZ VOTRE NOM POUR REJOINDRE", "it": "INSERISCI IL TUO NOME PER UNIRTI", "es": "INTRODUCE TU NOMBRE PARA UNIRTE"],
        "squad_code_card_title": ["en": "SQUAD CODE", "de": "SQUAD-CODE", "fr": "CODE DE LA SQUAD", "it": "CODICE SQUAD", "es": "CÓDIGO DE SQUAD"],
        "squad_qr_modal_title": ["en": "SQUAD QR CODE", "de": "SQUAD QR-CODE", "fr": "QR CODE SQUAD", "it": "QR CODE SQUAD", "es": "CÓDIGO QR SQUAD"],
        "squad_qr_instruction": ["en": "Scan from another rider's KTM app or enter code to join", "de": "Mit der KTM-App eines anderen Fahrers scannen oder Code eingeben", "fr": "Scannez depuis l'app KTM d'un autre pilote ou entrez le code", "it": "Scansiona dall'app KTM di un altro pilota o inserisci il codice", "es": "Escanea desde la app KTM de otro piloto o introduce el código"],
        "squad_share_qr_btn": ["en": "SHARE QR & CODE", "de": "QR & CODE TEILEN", "fr": "PARTAGER QR & CODE", "it": "CONDIVIDI QR E CODICE", "es": "COMPARTIR QR Y CÓDIGO"],
        "squad_radar_header": ["en": "SQUAD RADAR", "de": "SQUAD-RADAR", "fr": "RADAR SQUAD", "it": "RADAR SQUAD", "es": "RADAR SQUAD"],
        "squad_live_badge": ["en": "LIVE", "de": "LIVE", "fr": "DIRECT", "it": "LIVE", "es": "EN VIVO"],
        "squad_regroup_btn": ["en": "REGROUP", "de": "SAMMELN", "fr": "REGROUPER", "it": "RICOMPATTA", "es": "REAGRUPAR"],
        "squad_sos_btn": ["en": "SOS", "de": "SOS", "fr": "SOS", "it": "SOS", "es": "SOS"],
        "squad_end_ride_btn": ["en": "END SQUAD RIDE", "de": "SQUAD-FAHRT BEENDEN", "fr": "TERMINER LA SORTIE", "it": "TERMINA VIAGGIO SQUAD", "es": "FINALIZAR SALIDA DE GRUPO"],
        "squad_leave_btn": ["en": "LEAVE SQUAD", "de": "SQUAD VERLASSEN", "fr": "QUITTER LA SQUAD", "it": "LASCIA SQUAD", "es": "SALIR DE LA SQUAD"],
        "squad_audio_title": ["en": "SQUAD AUDIO & HELMET ALERTS", "de": "SQUAD AUDIO & HELM-HINWEISE", "fr": "AUDIO SQUAD & ALERTES CASQUE", "it": "AUDIO SQUAD E AVVISI CASCO", "es": "AUDIO DE GRUPO Y ALERTAS DE CASCO"],
        "squad_audio_active_sub": ["en": "Active • Independent of Navigation Sound", "de": "Aktiv • Unabhängig vom Navigations-Ton", "fr": "Actif • Indépendant du son de navigation", "it": "Attivo • Indipendente dall'audio navigazione", "es": "Activo • Independiente del sonido de navegación"],
        "squad_audio_muted_sub": ["en": "Squad Audio Muted (Independent)", "de": "Squad-Audio stummgeschaltet (Unabhängig)", "fr": "Audio Squad muet (Indépendant)", "it": "Audio Squad disattivato (Indipendente)", "es": "Audio de grupo silenciado (Independiente)"],
        "squad_audio_chimes": ["en": "Sound Chimes (Join/SOS/Leave)", "de": "Signaltöne (Beitritt/SOS/Verlassen)", "fr": "Signaux sonores (Entrée/SOS/Sortie)", "it": "Segnali acustici (Unione/SOS/Uscita)", "es": "Señales acústicas (Unirse/SOS/Salir)"],
        "squad_audio_voice": ["en": "Voice Announcements (Spoken)", "de": "Sprachansagen (Gesprochen)", "fr": "Annonces vocales (Parlées)", "it": "Annunci vocali (Parlati)", "es": "Anuncios por voz (Hablados)"],
        "squad_status_moving": ["en": "MOVING", "de": "IN FAHRT", "fr": "EN ROUTE", "it": "IN MOVIMENTO", "es": "EN MARCHA"],
        "squad_status_stopped": ["en": "STOPPED", "de": "ANGEHALTEN", "fr": "ARRÊTÉ", "it": "FERMO", "es": "DETENIDO"],
        "squad_status_sos": ["en": "SOS", "de": "SOS", "fr": "SOS", "it": "SOS", "es": "SOS"],
        "squad_status_offline": ["en": "OFFLINE", "de": "OFFLINE", "fr": "HORS LIGNE", "it": "OFFLINE", "es": "DESCONECTADO"],
        "squad_role_leader": ["en": "LEADER", "de": "LEADER", "fr": "LEADER", "it": "LEADER", "es": "LÍDER"],
        "squad_role_sweeper": ["en": "SWEEPER", "de": "SCHLUSSLICHT", "fr": "SERRE-FILE", "it": "SCOPA", "es": "ESCOBA"],
        "squad_manage_rider_title": ["en": "Manage Rider", "de": "Fahrer verwalten", "fr": "Gérer le pilote", "it": "Gestisci pilota", "es": "Gestionar piloto"],
        "squad_make_leader": ["en": "Make Squad Leader", "de": "Zum Leader ernennen", "fr": "Nommer leader", "it": "Nomina leader", "es": "Hacer líder"],
        "squad_assign_sweeper": ["en": "Assign as Sweeper", "de": "Als Schlusslicht zuweisen", "fr": "Assigner comme serre-file", "it": "Assegna come scopa", "es": "Asignar como escoba"],
        "squad_remove_sweeper": ["en": "Remove as Sweeper", "de": "Als Schlusslicht entfernen", "fr": "Retirer le rôle de serre-file", "it": "Rimuovi ruolo scopa", "es": "Quitar como escoba"],
        "squad_focus_map": ["en": "Focus on Map", "de": "Auf Karte zentrieren", "fr": "Centrer sur la carte", "it": "Mostra sulla mappa", "es": "Centrar en mapa"],
        "squad_remove_member": ["en": "Remove from Squad", "de": "Aus Squad entfernen", "fr": "Retirer du groupe", "it": "Rimuovi da Squad", "es": "Eliminar del grupo"],
        "squad_camera_perm_title": ["en": "CAMERA ACCESS REQUIRED", "de": "KAMERAZUGRIFF ERFORDERLICH", "fr": "ACCÈS APPAREIL PHOTO REQUIS", "it": "ACCESSO ALLA FOTOCAMERA RICHIESTO", "es": "ACCESO A LA CÁMARA REQUERIDO"],
        "squad_camera_perm_desc": ["en": "Please enable camera access in iOS Settings to scan Squad QR codes.", "de": "Bitte aktivieren Sie den Kamerazugriff in den iOS-Einstellungen, um Squad-QR-Codes zu scannen.", "fr": "Veuillez autoriser l'accès à l'appareil photo dans les réglages pour scanner les QR codes.", "it": "Abilita l'accesso alla fotocamera nelle impostazioni iOS per scansionare i codici QR.", "es": "Permite el acceso a la cámara en los ajustes de iOS para escanear códigos QR."],
        "squad_open_settings": ["en": "OPEN SETTINGS", "de": "EINSTELLUNGEN ÖFFNEN", "fr": "OUVRIR LES RÉGLAGES", "it": "APRI IMPOSTAZIONI", "es": "ABRIR AJUSTES"],
        "squad_scan_qr_title": ["en": "SCAN SQUAD QR CODE", "de": "SQUAD QR-CODE SCANNEN", "fr": "SCANNER LE QR CODE", "it": "SCANSIONA QR CODE SQUAD", "es": "ESCANEAR CÓDIGO QR SQUAD"],
        "squad_locating": ["en": "Locating...", "de": "Wird geortet...", "fr": "Localisation...", "it": "Localizzazione...", "es": "Localizando..."],

        // ─── Dashboard Screen ───
        "dash_app_title": ["en": "RIDECONNECT", "de": "RIDECONNECT", "fr": "RIDECONNECT", "it": "RIDECONNECT", "es": "RIDECONNECT"],
        "dash_ble_connected": ["en": "CONNECTED", "de": "VERBUNDEN", "fr": "CONNECTÉ", "it": "CONNESSO", "es": "CONECTADO"],
        "dash_ble_connecting": ["en": "CONNECTING", "de": "VERBINDE...", "fr": "CONNEXION...", "it": "CONNESSIONE...", "es": "CONECTANDO..."],
        "dash_ble_disconnected": ["en": "NOT CONNECTED", "de": "NICHT VERBUNDEN", "fr": "DÉCONNECTÉ", "it": "NON CONNESSO", "es": "NO CONECTADO"],
        "dash_ble_off": ["en": "BLUETOOTH OFF", "de": "BLUETOOTH AUS", "fr": "BLUETOOTH DÉSACTIVÉ", "it": "BLUETOOTH OFF", "es": "BLUETOOTH APAGADO"],
        "dash_ble_error": ["en": "ERROR", "de": "FEHLER", "fr": "ERREUR", "it": "ERRORE", "es": "ERROR"],
        "conn_status_connected": ["en": "CONNECTED", "de": "VERBUNDEN", "fr": "CONNECTÉ", "it": "CONNESSO", "es": "CONECTADO"],
        "conn_status_connecting": ["en": "CONNECTING...", "de": "VERBINDE...", "fr": "CONNEXION...", "it": "CONNESSIONE...", "es": "CONECTANDO..."],
        "conn_status_not_connected": ["en": "NOT CONNECTED", "de": "NICHT VERBUNDEN", "fr": "DÉCONNECTÉ", "it": "NON CONNESSO", "es": "NO CONECTADO"],
        "conn_status_bt_off": ["en": "BLUETOOTH OFF", "de": "BLUETOOTH AUS", "fr": "BLUETOOTH DÉSACTIVÉ", "it": "BLUETOOTH OFF", "es": "BLUETOOTH APAGADO"],
        "conn_status_error": ["en": "ERROR", "de": "FEHLER", "fr": "ERREUR", "it": "ERRORE", "es": "ERROR"],
        "dash_temp_label": ["en": "TEMPERATURE", "de": "TEMPERATUR", "fr": "TEMPÉRATURE", "it": "TEMPERATURA", "es": "TEMPERATURA"],
        "dash_stat_temp": ["en": "TEMPERATURE", "de": "TEMPERATUR", "fr": "TEMPÉRATURE", "it": "TEMPERATURA", "es": "TEMPERATURA"],
        "dash_heading_label": ["en": "HEADING", "de": "KOMPASS", "fr": "CAP", "it": "DIREZIONE", "es": "RUMBO"],
        "dash_stat_heading": ["en": "HEADING", "de": "KOMPASS", "fr": "CAP", "it": "DIREZIONE", "es": "RUMBO"],
        "dash_altitude_label": ["en": "ALTITUDE", "de": "HÖHE", "fr": "ALTITUDE", "it": "ALTITUDINE", "es": "ALTITUD"],
        "dash_stat_altitude": ["en": "ALTITUDE", "de": "HÖHE", "fr": "ALTITUDE", "it": "ALTITUDINE", "es": "ALTITUD"],
        "dash_bike_connected_sub": ["en": "Connected via Bluetooth", "de": "Über Bluetooth verbunden", "fr": "Connecté via Bluetooth", "it": "Connesso via Bluetooth", "es": "Conectado por Bluetooth"],
        "dash_bike_tap_connect_sub": ["en": "Tap to connect via Bluetooth", "de": "Tippen zum Verbinden über Bluetooth", "fr": "Appuyez pour connecter en Bluetooth", "it": "Tocca per connettere via Bluetooth", "es": "Toca para conectar por Bluetooth"],
        "dash_reconnect_bike_btn": ["en": "RECONNECT BIKE", "de": "BIKE VERBINDEN", "fr": "RECONNECTER MOTO", "it": "RICONNETTI MOTO", "es": "RECONECTAR MOTO"],
        "dash_reconnect_bike": ["en": "RECONNECT BIKE", "de": "BIKE VERBINDEN", "fr": "RECONNECTER MOTO", "it": "RICONNETTI MOTO", "es": "RECONECTAR MOTO"],
        "dash_spec_engine": ["en": "Engine", "de": "Motor", "fr": "Moteur", "it": "Motore", "es": "Motor"],
        "dash_spec_power": ["en": "Power", "de": "Leistung", "fr": "Puissance", "it": "Potenza", "es": "Potencia"],
        "dash_spec_torque": ["en": "Torque", "de": "Drehmoment", "fr": "Couple", "it": "Coppia", "es": "Par"],
        "dash_spec_weight": ["en": "Weight", "de": "Gewicht", "fr": "Poids", "it": "Peso", "es": "Peso"],
        "dash_recording_ride_title": ["en": "RECORDING RIDE", "de": "FAHRT WIRD AUFGEZEICHNET", "fr": "ENREGISTREMENT DU TRAJET", "it": "REGISTRAZIONE VIAGGIO", "es": "GRABANDO RUTA"],
        "dash_recording_ride": ["en": "RECORDING RIDE", "de": "FAHRT WIRD AUFGEZEICHNET", "fr": "ENREGISTREMENT DU TRAJET", "it": "REGISTRAZIONE VIAGGIO", "es": "GRABANDO RUTA"],
        "dash_finish_ride_btn": ["en": "FINISH RIDE", "de": "FAHRT BEENDEN", "fr": "TERMINER TRAJET", "it": "TERMINA VIAGGIO", "es": "FINALIZAR RUTA"],
        "dash_finish_ride": ["en": "FINISH RIDE", "de": "FAHRT BEENDEN", "fr": "TERMINER TRAJET", "it": "TERMINA VIAGGIO", "es": "FINALIZAR RUTA"],
        "dash_active_nav_title": ["en": "ACTIVE NAVIGATION", "de": "AKTIVE NAVIGATION", "fr": "NAVIGATION ACTIVE", "it": "NAVIGAZIONE ATTIVA", "es": "NAVEGACIÓN ACTIVA"],
        "dash_active_nav": ["en": "ACTIVE NAVIGATION", "de": "AKTIVE NAVIGATION", "fr": "NAVIGATION ACTIVE", "it": "NAVIGAZIONE ATTIVA", "es": "NAVEGACIÓN ACTIVA"],
        "dash_ecu_title": ["en": "ECU Telemetry Stream", "de": "ECU-Telemetriestrom", "fr": "Flux télémétrique ECU", "it": "Flusso telemetria ECU", "es": "Telemetría ECU en vivo"],
        "dash_ecu_rpm": ["en": "Engine RPM", "de": "Motordrehzahl", "fr": "Régime moteur", "it": "Giri motore", "es": "RPM del motor"],
        "dash_ecu_battery": ["en": "Battery Voltage", "de": "Batteriespannung", "fr": "Tension batterie", "it": "Voltaggio batteria", "es": "Voltaje de batería"],
        "dash_stats_title": ["en": "RIDING STATISTICS", "de": "FAHRT-STATISTIKEN", "fr": "STATISTIQUES DE CONDUITE", "it": "STATISTICHE DI GUIDA", "es": "ESTADÍSTICAS DE CONDUCCIÓN"],
        "dash_riding_stats": ["en": "RIDING STATISTICS", "de": "FAHRT-STATISTIKEN", "fr": "STATISTIQUES DE CONDUITE", "it": "STATISTICHE DI GUIDA", "es": "ESTADÍSTICAS DE CONDUCCIÓN"],
        "dash_total_dist": ["en": "Total Distance", "de": "Gesamtdistanz", "fr": "Distance totale", "it": "Distanza totale", "es": "Distancia total"],
        "dash_total_distance": ["en": "Total Distance", "de": "Gesamtdistanz", "fr": "Distance totale", "it": "Distanza totale", "es": "Distancia total"],
        "dash_total_rides": ["en": "Total Rides", "de": "Gesamtfahrten", "fr": "Trajets totaux", "it": "Viaggi totali", "es": "Rutas totales"],
        "dash_total_hours": ["en": "Total Hours", "de": "Gesamtstunden", "fr": "Heures totales", "it": "Ore totali", "es": "Horas totales"],
        "dash_recent_activities": ["en": "RECENT ACTIVITIES", "de": "LETZTE AKTIVITÄTEN", "fr": "ACTIVITÉS RÉCENTES", "it": "ATTIVITÀ RECENTI", "es": "ACTIVIDADES RECIENTES"],
        "dash_no_rides_title": ["en": "NO RIDES RECORDED YET", "de": "NOCH KEINE FAHRTEN AUFGEZEICHNET", "fr": "AUCUN TRAJET ENREGISTRÉ", "it": "NESSUN VIAGGIO REGISTRATO", "es": "AÚN NO HAY RUTAS GRABADAS"],
        "dash_no_rides_sub": ["en": "Start navigating to save your first ride.", "de": "Starten Sie eine Navigation, um Ihre erste Fahrt zu speichern.", "fr": "Lancez une navigation pour enregistrer votre premier trajet.", "it": "Avvia la navigazione per salvare il tuo primo viaggio.", "es": "Inicia la navegación para guardar tu primera ruta."],
        "rides_empty_title": ["en": "NO RIDES RECORDED YET", "de": "NOCH KEINE FAHRTEN AUFGEZEICHNET", "fr": "AUCUN TRAJET ENREGISTRÉ", "it": "NESSUN VIAGGIO REGISTRATO", "es": "AÚN NO HAY RUTAS GRABADAS"],
        "rides_empty_desc": ["en": "Start navigating to save your first ride.", "de": "Starten Sie eine Navigation, um Ihre erste Fahrt zu speichern.", "fr": "Lancez une navigation pour enregistrer votre premier trajet.", "it": "Avvia la navigazione per salvare il tuo primo viaggio.", "es": "Inicia la navegación para guardar tu primera ruta."],
        "rides_stat_distance": ["en": "Distance", "de": "Distanz", "fr": "Distance", "it": "Distanza", "es": "Distancia"],
        "rides_stat_duration": ["en": "Duration", "de": "Dauer", "fr": "Durée", "it": "Durata", "es": "Duración"],
        "dash_view_active_nav": ["en": "VIEW ACTIVE NAVIGATION", "de": "AKTIVE NAVIGATION ANZEIGEN", "fr": "VOIR LA NAVIGATION ACTIVE", "it": "MOSTRA NAVIGAZIONE ATTIVA", "es": "VER NAVEGACIÓN ACTIVA"],
        "dash_start_motorcycle_nav": ["en": "START MOTORCYCLE NAVIGATION", "de": "MOTORRAD-NAVIGATION STARTEN", "fr": "LANCER LA NAVIGATION MOTO", "it": "AVVIA NAVIGAZIONE MOTO", "es": "INICIAR NAVEGACIÓN EN MOTO"],
        "dash_popup_temp_title": ["en": "Ambient Temperature", "de": "Umgebungstemperatur", "fr": "Température ambiante", "it": "Temperatura ambiente", "es": "Temperatura ambiente"],
        "dash_popup_temp_desc": ["en": "Monitors ambient air temperature in real-time. Temperature readings assist in evaluating riding conditions, engine heat efficiency, and tire temperature impacts.", "de": "Überwacht die Umgebungslufttemperatur in Echtzeit. Die Werte helfen bei der Einschätzung von Fahrbedingungen, Motortemperatur und Reifengrip.", "fr": "Surveille la température de l'air ambiant en temps réel pour évaluer les conditions de conduite.", "it": "Monitora la temperatura dell'aria ambiente in tempo reale per valutare le condizioni di guida.", "es": "Monitoriza la temperatura del aire ambiente en tiempo real para evaluar las condiciones de conducción."],
        "dash_popup_compass_title": ["en": "Compass Heading", "de": "Kompassausrichtung", "fr": "Cap de la boussole", "it": "Direzione bussola", "es": "Rumbo de brújula"],
        "dash_popup_compass_desc": ["en": "Displays real-time compass heading derived from your phone's magnetometer. Useful for geographical orientation, route checking, and general navigation calibration.", "de": "Zeigt die aktuelle Kompassrichtung über das Magnetometer des Telefons an. Nützlich zur geografischen Orientierung und Kalibrierung.", "fr": "Affiche le cap de la boussole en temps réel via le magnétomètre du téléphone pour l'orientation.", "it": "Mostra la direzione della bussola in tempo reale per l'orientamento geografico.", "es": "Muestra el rumbo de la brújula en tiempo real para la orientación geográfica y comprobación de rutas."],
        "dash_popup_alt_title": ["en": "Barometric Altitude", "de": "Barometrische Höhe", "fr": "Altitude barométrique", "it": "Altitudine barometrica", "es": "Altitud barométrica"],
        "dash_popup_alt_desc": ["en": "Displays your current elevation above sea level using phone GPS triangulation and barometric sensors. Ideal for monitoring elevation gain and pass heights during climbs.", "de": "Zeigt die aktuelle Höhe über dem Meeresspiegel mittels GPS und Barometersensor an. Ideal für Pässe und Bergtouren.", "fr": "Affiche l'altitude actuelle au-dessus du niveau de la mer via le GPS et les capteurs barométriques.", "it": "Mostra l'altitudine sul livello del mare tramite GPS e sensori barometrici.", "es": "Muestra tu elevación actual sobre el level del mar usando sensores GPS y barométricos."],
        "dash_ftue_welcome_sub": ["en": "Your KTM companion engine is configured. Follow these brief steps to start:", "de": "Ihr KTM-Begleitsystem ist bereit. Befolgen Sie diese Schritte zum Starten:", "fr": "Votre moteur compagnon KTM est configuré. Suivez ces étapes pour commencer :", "it": "Il tuo compagno KTM è configurato. Segui questi passaggi per iniziare:", "es": "Tu sistema KTM está configurado. Sigue estos pasos para comenzar:"],
        "dash_ftue_sub": ["en": "Your KTM companion engine is configured. Follow these brief steps to start:", "de": "Ihr KTM-Begleitsystem ist bereit. Befolgen Sie diese Schritte zum Starten:", "fr": "Votre moteur compagnon KTM est configuré. Suivez ces étapes pour commencer :", "it": "Il tuo compagno KTM è configurato. Segui questi passaggi per iniziare:", "es": "Tu sistema KTM está configurado. Sigue estos pasos para comenzar:"],
        "dash_ftue_step1_title": ["en": "Connect Your Bike", "de": "Motorrad koppeln", "fr": "Connecter votre moto", "it": "Connetti la tua moto", "es": "Conectar tu moto"],
        "dash_ftue_step1_desc": ["en": "Tap the top-left Bluetooth icon to pair your dashboard screen.", "de": "Tippen Sie oben links auf das Bluetooth-Symbol, um das Display zu koppeln.", "fr": "Appuyez sur l'icône Bluetooth en haut à gauche pour associer votre écran.", "it": "Tocca l'icona Bluetooth in alto a sinistra per associare il cruscotto.", "es": "Toca el icono de Bluetooth arriba a la izquierda para emparejar la pantalla."],
        "dash_ftue_step2_title": ["en": "Explore Navigation", "de": "Navigation erkunden", "fr": "Explorer la navigation", "it": "Esplora navigazione", "es": "Explorar navegación"],
        "dash_ftue_step2_desc": ["en": "Enter your destination and stream instructions to TFT dashboard.", "de": "Geben Sie Ihr Ziel ein und übertragen Sie Anweisungen ans TFT-Display.", "fr": "Entrez votre destination et transmettez les instructions au tableau de bord.", "it": "Inserisci la destinazione e trasmetti le istruzioni al display TFT.", "es": "Introduce tu destino y transmite las instrucciones a la pantalla TFT."],
        "dash_ftue_view_guide": ["en": "VIEW SETUP GUIDE", "de": "SETUP-ANLEITUNG ANZEIGEN", "fr": "VOIR LE GUIDE", "it": "MOSTRA GUIDA", "es": "VER GUÍA DE CONFIGURACIÓN"],
        "dash_view_setup_guide": ["en": "VIEW SETUP GUIDE", "de": "SETUP-ANLEITUNG ANZEIGEN", "fr": "VOIR LE GUIDE", "it": "MOSTRA GUIDA", "es": "VER GUÍA DE CONFIGURACIÓN"],
        "dash_ftue_start_ride": ["en": "START RIDE", "de": "FAHRT STARTEN", "fr": "DÉMARRER LE TRAJET", "it": "AVVIA VIAGGIO", "es": "INICIAR RUTA"],
        "dash_start_ride_btn": ["en": "START RIDE", "de": "FAHRT STARTEN", "fr": "DÉMARRER LE TRAJET", "it": "AVVIA VIAGGIO", "es": "INICIAR RUTA"],
        "dash_ready_to_race": ["en": "READY TO RACE", "de": "READY TO RACE", "fr": "READY TO RACE", "it": "READY TO RACE", "es": "READY TO RACE"],

        // ─── Rides & Routes Screen ───
        "rides_header_title": ["en": "RIDES & ROUTES", "de": "FAHRTEN & ROUTEN", "fr": "TRAJETS ET ITINÉRAIRES", "it": "VIAGGI E PERCORSI", "es": "VIAJES Y RUTAS"],
        "rides_title": ["en": "RIDES & ROUTES", "de": "FAHRTEN & ROUTEN", "fr": "TRAJETS ET ITINÉRAIRES", "it": "VIAGGI E PERCORSI", "es": "VIAJES Y RUTAS"],
        "rides_header_sub": ["en": "Review your history, speeds, and map routes.", "de": "Verlauf, Geschwindigkeiten und Routen ansehen.", "fr": "Consultez l'historique, les vitesses et les itinéraires.", "it": "Rivedi cronologia, velocità e percorsi.", "es": "Revisa tu historial, velocidades y rutas en el mapa."],
        "rides_subtitle": ["en": "Review your history, speeds, and map routes.", "de": "Verlauf, Geschwindigkeiten und Routen ansehen.", "fr": "Consultez l'historique, les vitesses et les itinéraires.", "it": "Rivedi cronologia, velocità e percorsi.", "es": "Revisa tu historial, velocidades y rutas en el mapa."],
        "rides_subtab_history": ["en": "RIDE HISTORY", "de": "FAHRTEN-HISTORIE", "fr": "HISTORIQUE", "it": "CRONOLOGIA VIAGGI", "es": "HISTORIAL DE RUTAS"],
        "rides_tab_history": ["en": "RIDE HISTORY", "de": "FAHRTEN-HISTORIE", "fr": "HISTORIQUE", "it": "CRONOLOGIA VIAGGI", "es": "HISTORIAL DE RUTAS"],
        "rides_subtab_routes": ["en": "IMPORTED ROUTES", "de": "IMPORTIERTE ROUTEN", "fr": "ITINÉRAIRES IMPORTÉS", "it": "PERCORSI IMPORTATI", "es": "RUTAS IMPORTADAS"],
        "rides_tab_imported": ["en": "IMPORTED ROUTES", "de": "IMPORTIERTE ROUTEN", "fr": "ITINÉRAIRES IMPORTÉS", "it": "PERCORSI IMPORTATI", "es": "RUTAS IMPORTADAS"],
        "rides_recording_progress": ["en": "RECORDING RIDE IN PROGRESS", "de": "FAHRTAUFZEICHNUNG LÄUFT", "fr": "ENREGISTREMENT DU TRAJET EN COURS", "it": "REGISTRAZIONE VIAGGIO IN CORSO", "es": "GRABACIÓN DE RUTA EN CURSO"],
        "rides_stat_total": ["en": "Total", "de": "Gesamt", "fr": "Total", "it": "Totale", "es": "Total"],
        "rides_stat_hours": ["en": "Hours", "de": "Stunden", "fr": "Heures", "it": "Ore", "es": "Horas"],
        "rides_stat_max_speed": ["en": "Max Speed", "de": "Max. Tempo", "fr": "Vitesse max", "it": "Vel. massima", "es": "Vel. máxima"],
        "rides_stat_avg_speed": ["en": "Avg Speed", "de": "Durchschn. Tempo", "fr": "Vitesse moy.", "it": "Vel. media", "es": "Vel. media"],
        "rides_manual_record_btn": ["en": "START MANUAL RIDE RECORDING", "de": "MANUELLE FAHRTAUFZEICHNUNG STARTEN", "fr": "DÉMARRER ENREGISTREMENT MANUEL", "it": "AVVIA REGISTRAZIONE MANUALE", "es": "INICIAR GRABACIÓN MANUAL"],
        "rides_start_recording": ["en": "START RECORDING", "de": "FAHRT STARTEN", "fr": "DÉMARRER LE TRAJET", "it": "AVVIA REGISTRAZIONE", "es": "INICIAR GRABACIÓN"],
        "rides_record_a_ride": ["en": "RECORD A RIDE", "de": "FAHRT AUFZEICHNEN", "fr": "ENREGISTRER UN TRAJET", "it": "REGISTRA UN VIAGGIO", "es": "GRABAR UNA RUTA"],
        "rides_import_gpx_btn": ["en": "IMPORT OFFLINE GPX", "de": "OFFLINE-GPX IMPORTIEREN", "fr": "IMPORTER UN FICHIER GPX", "it": "IMPORTA GPX OFFLINE", "es": "IMPORTAR GPX SIN CONEXIÓN"],
        "rides_import_gpx": ["en": "IMPORT GPX", "de": "GPX IMPORTIEREN", "fr": "IMPORTER GPX", "it": "IMPORTA GPX", "es": "IMPORTAR GPX"],
        "rides_empty_history_title": ["en": "NO RIDES RECORDED YET", "de": "NOCH KEINE FAHRTEN AUFGEZEICHNET", "fr": "AUCUN TRAJET ENREGISTRÉ", "it": "NESSUN VIAGGIO REGISTRATO", "es": "AÚN NO HAY RUTAS GRABADAS"],
        "rides_empty_history_desc": ["en": "Start a ride, connect to your bike, or tap record to log your GPS telemetry, speed, and route.", "de": "Starten Sie eine Fahrt oder koppeln Sie Ihr Bike, um GPS-Telemetrie, Tempo und Route aufzuzeichnen.", "fr": "Lancez un trajet ou associez votre moto pour enregistrer la télémétrie GPS, la vitesse et l'itinéraire.", "it": "Avvia un viaggio o connetti la moto per registrare telemetria GPS, velocità e percorso.", "es": "Inicia una ruta o conecta tu moto para registrar telemetría GPS, velocidad y recorrido."],
        "rides_empty_routes_title": ["en": "NO IMPORTED GPX ROUTES", "de": "KEINE GPX-ROUTEN IMPORTIERT", "fr": "AUCUN ITINÉRAIRE GPX IMPORTÉ", "it": "NESSUN PERCORSO GPX IMPORTATO", "es": "SIN RUTAS GPX IMPORTADAS"],
        "rides_empty_routes_desc": ["en": "Import GPX route files to view trackpoints, elevation profiles, and stream navigation to your KTM TFT screen.", "de": "Importieren Sie GPX-Dateien, um Wegpunkte und Höhenprofile anzuzeigen und auf das TFT-Display zu streamen.", "fr": "Importez des fichiers GPX pour afficher les profils d'altitude et naviguer sur l'écran TFT.", "it": "Importa file GPX per visualizzare profili altimetrici e trasmettere la navigazione al display TFT.", "es": "Importa archivos GPX para ver perfiles de elevación y navegar en la pantalla TFT KTM."],
        "rides_empty_gpx_title": ["en": "NO IMPORTED GPX ROUTES", "de": "KEINE GPX-ROUTEN IMPORTIERT", "fr": "AUCUN ITINÉRAIRE GPX IMPORTÉ", "it": "NESSUN PERCORSO GPX IMPORTATO", "es": "SIN RUTAS GPX IMPORTADAS"],
        "rides_empty_gpx_desc": ["en": "Import GPX route files to view trackpoints, elevation profiles, and stream navigation to your KTM TFT screen.", "de": "Importieren Sie GPX-Dateien, um Wegpunkte und Höhenprofile anzuzeigen und auf das TFT-Display zu streamen.", "fr": "Importez des fichiers GPX pour afficher les profils d'altitude et naviguer sur l'écran TFT.", "it": "Importa file GPX per visualizzare profili altimetrici e trasmettere la navigazione al display TFT.", "es": "Importa archivos GPX para ver perfiles de elevación y navegar en la pantalla TFT KTM."],
        "rides_item_start_time": ["en": "Start Time", "de": "Startzeit", "fr": "Heure de départ", "it": "Ora di inizio", "es": "Hora de inicio"],
        "rides_detail_start_time": ["en": "Start Time", "de": "Startzeit", "fr": "Heure de départ", "it": "Ora di inizio", "es": "Hora de inicio"],
        "rides_item_end_time": ["en": "End Time", "de": "Endzeit", "fr": "Heure d'arrivée", "it": "Ora di fine", "es": "Hora de finalización"],
        "rides_detail_end_time": ["en": "End Time", "de": "Endzeit", "fr": "Heure d'arrivée", "it": "Ora di fine", "es": "Hora de finalización"],
        "rides_item_elevation_gain": ["en": "Elevation Gain", "de": "Höhenmeter", "fr": "Dénivelé positif", "it": "Dislivello positivo", "es": "Desnivel positivo"],
        "rides_detail_elev_gain": ["en": "Elevation Gain", "de": "Höhenmeter", "fr": "Dénivelé", "it": "Dislivello", "es": "Desnivel"],
        "rides_item_details_btn": ["en": "DETAILS", "de": "DETAILS", "fr": "DÉTAILS", "it": "DETTAGLI", "es": "DETALLES"],
        "rides_btn_details": ["en": "DETAILS", "de": "DETAILS", "fr": "DÉTAILS", "it": "DETTAGLI", "es": "DETALLES"],
        "rides_btn_delete": ["en": "DELETE RIDE", "de": "FAHRT LÖSCHEN", "fr": "SUPPRIMER LE TRAJET", "it": "ELIMINA VIAGGIO", "es": "ELIMINAR RUTA"],
        
        // Ride Detail Screen
        "ride_detail_no_gps": ["en": "NO GPS ROUTE TRACE AVAILABLE", "de": "KEINE GPS-ROUTE VERFÜGBAR", "fr": "AUCUNE TRACE GPS DISPONIBLE", "it": "NESSUNA TRACCIA GPS DISPONIBILE", "es": "SIN TRAZA GPS DISPONIBLE"],
        "ride_detail_view_map": ["en": "VIEW INTERACTIVE MAP", "de": "INTERAKTIVE KARTE ÖFFNEN", "fr": "VOIR LA CARTE INTERACTIVE", "it": "MOSTRA MAPPA INTERATTIVA", "es": "VER MAPA INTERACTIVO"],
        "ride_detail_nav_endpoint": ["en": "START NAVIGATION TO END POINT", "de": "NAVIGATION ZUM ZIELPUNKT STARTEN", "fr": "NAVIGUER VERS LE POINT FINAL", "it": "NAVIGA VERSO IL PUNTO FINALE", "es": "INICIAR NAVEGACIÓN AL DESTINO FINAL"],
        "ride_detail_metrics_title": ["en": "ROUTE METRICS", "de": "ROUTEN-METRIKEN", "fr": "MÉTRIQUES DU PARCOURS", "it": "METRICHE DEL PERCORSO", "es": "MÉTRICAS DE RUTA"],
        "ride_detail_top_speed": ["en": "TOP SPEED", "de": "MAX. TEMPO", "fr": "VITESSE MAX", "it": "VEL. MASSIMA", "es": "VEL. MÁXIMA"],
        "ride_detail_moving_time": ["en": "MOVING TIME", "de": "FAHRZEIT", "fr": "TEMPS EN MOUVEMENT", "it": "TEMPO IN MOVIMENTO", "es": "TIEMPO EN MARCHA"],
        "ride_detail_total_time": ["en": "TOTAL TIME", "de": "GESAMTZEIT", "fr": "TEMPS TOTAL", "it": "TEMPO TOTALE", "es": "TIEMPO TOTAL"],
        "ride_detail_elev_gain": ["en": "ELEV. GAIN", "de": "HÖHENMETER", "fr": "DÉNIVELÉ", "it": "DISLIVELLO", "es": "DESNIVEL"],
        "ride_detail_speed_profile": ["en": "SPEED PROFILE", "de": "GESCHWINDIGKEITSPROFIL", "fr": "PROFIL DE VITESSE", "it": "PROFILO DI VELOCITÀ", "es": "PERFIL DE VELOCIDAD"],
        "ride_detail_elevation_profile": ["en": "ELEVATION PROFILE", "de": "HÖHENPROFIL", "fr": "PROFIL D'ALTITUDE", "it": "PROFILO ALTIMETRICO", "es": "PERFIL DE ELEVACIÓN"],
        "ride_detail_segments_title": ["en": "MATCHED ROAD SEGMENTS", "de": "ÜBEREINSTIMMENDE SEGMENTE", "fr": "SEGMENTS ROUTIERS CORRESPONDANTS", "it": "SEGMENTI STRADALI RILEVATI", "es": "SEGMENTOS DE CARRETERA COINCIDENTES"],
        "ride_detail_view_leaderboard": ["en": "View Leaderboard", "de": "Rangliste ansehen", "fr": "Voir le classement", "it": "Vedi classifica", "es": "Ver clasificación"],
        "ride_detail_share_gpx": ["en": "SHARE GPX JOURNAL FILE", "de": "GPX-JOURNALDATEI TEILEN", "fr": "PARTAGER LE FICHIER GPX", "it": "CONDIVIDI FILE GPX", "es": "COMPARTIR ARCHIVO GPX"],
        "segment_standings_title": ["en": "Segment Standings", "de": "Segment-Rangliste", "fr": "Classement du segment", "it": "Classifica del segmento", "es": "Clasificación del segmento"],
        "segment_no_attempts": ["en": "No recorded attempts on this segment", "de": "Noch keine Versuche auf diesem Segment aufgezeichnet", "fr": "Aucune tentative enregistrée sur ce segment", "it": "Nessun tentativo registrato su questo segmento", "es": "Sin intentos registrados en este segmento"],
        "ride_trace_map_title": ["en": "Ride Trace Map", "de": "Strecken-Karte", "fr": "Carte du trajet", "it": "Mappa traccia viaggio", "es": "Mapa de la ruta"],

        // ─── Fuel & Service Screen ───
        "fuel_header_title": ["en": "FUEL & SERVICE", "de": "TANKEN & SERVICE", "fr": "CARBURANT ET ENTRETIEN", "it": "CARBURANTE E TAGLIANDI", "es": "COMBUSTIBLE Y SERVICIO"],
        "fuel_header_sub": ["en": "Track every fill-up and maintenance cost.", "de": "Jeden Tankvorgang und Wartungskosten erfassen.", "fr": "Suivez chaque plein et coût d'entretien.", "it": "Traccia ogni rifornimento e costo di manutenzione.", "es": "Controla cada repostaje y coste de mantenimiento."],
        "fuel_petrol_badge": ["en": "PETROL", "de": "BENZIN", "fr": "ESSENCE", "it": "BENZINA", "es": "GASOLINA"],
        "fuel_single_tank_badge": ["en": "SINGLE TANK", "de": "EINZELTANK", "fr": "RÉSERVOIR SIMPLE", "it": "SERBATOIO SINGOLO", "es": "DEPÓSITO ÚNICO"],
        "fuel_total_spent": ["en": "TOTAL SPENT", "de": "GESAMTAUSGABEN", "fr": "DÉPENSES TOTALES", "it": "TOTALE SPESO", "es": "TOTAL GASTADO"],
        "fuel_kpi_fuel": ["en": "FUEL SPEND", "de": "KRAFTSTOFF", "fr": "CARBURANT", "it": "CARBURANTE", "es": "COMBUSTIBLE"],
        "fuel_kpi_service": ["en": "SERVICE SPEND", "de": "SERVICE-KOSTEN", "fr": "ENTRETIEN", "it": "MANUTENZIONE", "es": "MANTENIMIENTO"],
        "fuel_kpi_efficiency": ["en": "AVG EFFICIENCY", "de": "DURCHSCHNITTSVERBRAUCH", "fr": "CONSOMMATION MOY.", "it": "EFFICIENZA MEDIA", "es": "CONSUMO MEDIO"],
        "fuel_kpi_cost_km": ["en": "COST / KM", "de": "KOSTEN / KM", "fr": "COÛT / KM", "it": "COSTO / KM", "es": "COSTE / KM"],
        "fuel_btn_add_fuel": ["en": "+ FUEL", "de": "+ TANKEN", "fr": "+ PLEIN", "it": "+ RIFORNIMENTO", "es": "+ REPOSTAJE"],
        "fuel_btn_add_service": ["en": "+ SERVICE", "de": "+ SERVICE", "fr": "+ ENTRETIEN", "it": "+ TAGLIANDO", "es": "+ SERVICIO"],
        "fuel_subtab_all": ["en": "ALL", "de": "ALLE", "fr": "TOUT", "it": "TUTTO", "es": "TODO"],
        "fuel_subtab_fuel": ["en": "FUEL", "de": "TANKEN", "fr": "CARBURANT", "it": "CARBURANTE", "es": "COMBUSTIBLE"],
        "fuel_subtab_services": ["en": "SERVICES", "de": "SERVICE", "fr": "ENTRETIEN", "it": "TAGLIANDI", "es": "SERVICIOS"],
        "fuel_empty_fuel_title": ["en": "No fuel fill-ups yet", "de": "Noch keine Tankvorgänge erfasst", "fr": "Aucun plein enregistré", "it": "Nessun rifornimento registrato", "es": "Sin repostajes registrados"],
        "fuel_empty_fuel_desc": ["en": "Tap + FUEL to log your first fill-up", "de": "Tippen Sie auf + TANKEN für Ihren ersten Eintrag", "fr": "Appuyez sur + PLEIN pour enregistrer votre premier plein", "it": "Tocca + RIFORNIMENTO per registrare il primo pieno", "es": "Toca + REPOSTAJE para registrar tu primer llenado"],
        "fuel_empty_service_title": ["en": "No service records yet", "de": "Noch keine Service-Einträge vorhanden", "fr": "Aucun entretien enregistré", "it": "Nessun tagliando registrato", "es": "Sin registros de servicio"],
        "fuel_empty_service_desc": ["en": "Tap + SERVICE to log a maintenance", "de": "Tippen Sie auf + SERVICE, um Wartungen zu protokollieren", "fr": "Appuyez sur + ENTRETIEN pour consigner une opération", "it": "Tocca + TAGLIANDO per registrare una manutenzione", "es": "Toca + SERVICIO para registrar un mantenimiento"],
        "fuel_empty_all_title": ["en": "No records yet", "de": "Noch keine Einträge vorhanden", "fr": "Aucun enregistrement", "it": "Nessun dato registrato", "es": "Sin registros aún"],
        "fuel_empty_all_desc": ["en": "Tap + FUEL or + SERVICE to get started", "de": "Tippen Sie auf + TANKEN oder + SERVICE, um zu beginnen", "fr": "Appuyez sur + PLEIN ou + ENTRETIEN pour commencer", "it": "Tocca + RIFORNIMENTO o + TAGLIANDO per iniziare", "es": "Toca + REPOSTAJE o + SERVICIO para comenzar"],
        "fuel_entry_full_badge": ["en": "FULL", "de": "VOLL", "fr": "PLEIN", "it": "PIENO", "es": "LLENO"],
        "fuel_entry_bill_chip": ["en": "BILL", "de": "BELEG", "fr": "FACTURE", "it": "SCONTRINO", "es": "FACTURA"],

        // Add Fuel Sheet
        "add_fuel_title": ["en": "LOG FUEL FILL-UP", "de": "TANKEN EINTRAGEN", "fr": "AJOUTER UN PLEIN", "it": "REGISTRA RIFORNIMENTO", "es": "REGISTRAR REPOSTAJE"],
        "add_fuel_sub": ["en": "Any two of litres / price / total — we'll work out the third.", "de": "Zwei beliebige Angaben aus Liter / Preis / Gesamt — den Rest berechnen wir.", "fr": "Deux valeurs parmi litres / prix / total suffisent, nous calculons la troisième.", "it": "Due valori tra litri / prezzo / totale: calcoleremo il terzo automaticamente.", "es": "Introduce dos datos de litros / precio / total y calcularemos el tercero."],
        "add_fuel_date": ["en": "DATE", "de": "DATUM", "fr": "DATE", "it": "DATA", "es": "FECHA"],
        "add_fuel_odometer": ["en": "ODOMETER", "de": "KILOMETERSTAND", "fr": "KILOMÉTRAGE", "it": "CHILOMETRAGGIO", "es": "KILOMETRAJE"],
        "add_fuel_litres": ["en": "LITRES", "de": "LITER", "fr": "LITRES", "it": "LITRI", "es": "LITROS"],
        "add_fuel_price": ["en": "PRICE / L", "de": "PREIS / L", "fr": "PRIX / L", "it": "PREZZO / L", "es": "PRECIO / L"],
        "add_fuel_total": ["en": "TOTAL COST", "de": "GESAMTKOSTEN", "fr": "COÛT TOTAL", "it": "COSTO TOTALE", "es": "COSTE TOTAL"],
        "add_fuel_full_tank": ["en": "FULL TANK", "de": "VOLLGETANKT", "fr": "RÉSERVOIR PLEIN", "it": "PIENO COMPLETO", "es": "DEPÓSITO LLENO"],
        "add_fuel_photo": ["en": "PUMP / BILL PHOTO", "de": "ZAPFSÄULE / BELEG-FOTO", "fr": "PHOTO POMPE / FACTURE", "it": "FOTO POMPA / SCONTRINO", "es": "FOTO SURTIDOR / TICKET"],
        "add_fuel_attach_photo": ["en": "ATTACH PUMP / BILL PHOTO", "de": "FOTO DER ZAPFSÄULE / DES BELEGS ANFÜGEN", "fr": "JOINDRE UNE PHOTO DE LA POMPE / FACTURE", "it": "ALLEGA FOTO POMPA / SCONTRINO", "es": "ADJUNTAR FOTO DEL SURTIDOR / FACTURA"],
        "add_fuel_notes": ["en": "NOTES (OPTIONAL)", "de": "NOTIZEN (OPTIONAL)", "fr": "NOTES (OPTIONNEL)", "it": "NOTE (OPZIONALE)", "es": "NOTAS (OPCIONAL)"],
        "add_fuel_notes_placeholder": ["en": "Station, grade, remarks…", "de": "Tankstelle, Kraftstoffsorte, Bemerkungen…", "fr": "Station, carburant, remarques…", "it": "Stazione, carburante, note…", "es": "Gasolinera, tipo de combustible, notas…"],
        "add_fuel_save_btn": ["en": "SAVE FILL-UP", "de": "TANKVORGANG SPEICHERN", "fr": "ENREGISTRER LE PLEIN", "it": "SALVA RIFORNIMENTO", "es": "GUARDAR REPOSTAJE"],

        // Add Service Sheet
        "add_service_title": ["en": "LOG SERVICE", "de": "SERVICE EINTRAGEN", "fr": "CONSIGNER UN ENTRETIEN", "it": "REGISTRA TAGLIANDO", "es": "REGISTRAR SERVICIO"],
        "add_service_sub": ["en": "Record cost, odometer & bill photo.", "de": "Kosten, Kilometerstand und Rechnungsfoto erfassen.", "fr": "Enregistrez le coût, le kilométrage et la photo de facture.", "it": "Registra costo, chilometraggio e foto della ricevuta.", "es": "Registra coste, kilometraje y foto de factura."],
        "add_service_what": ["en": "WHAT WAS DONE", "de": "DURCHGEFÜHRTE ARBEITEN", "fr": "TRAVAUX EFFECTUÉS", "it": "INTERVENTO ESEGUITO", "es": "TRABAJOS REALIZADOS"],
        "add_service_what_placeholder": ["en": "e.g. Oil & Filter Change", "de": "z.B. Öl- & Filterwechsel", "fr": "ex. Vidange et filtre", "it": "es. Cambio olio e filtro", "es": "ej. Cambio de aceite y filtro"],
        "add_service_amount": ["en": "AMOUNT SPENT", "de": "BETRAG", "fr": "MONTANT DÉPENSÉ", "it": "IMPORTO SPESO", "es": "IMPORTE GASTADO"],
        "add_service_photo": ["en": "BILL PHOTO", "de": "RECHNUNGSFOTO", "fr": "PHOTO DE FACTURE", "it": "FOTO RICEVUTA", "es": "FOTO DE FACTURA"],
        "add_service_attach_photo": ["en": "ATTACH BILL / RECEIPT", "de": "RECHNUNG / BELEG ANFÜGEN", "fr": "JOINDRE FACTURE / REÇU", "it": "ALLEGA RICEVUTA / SCONTRINO", "es": "ADJUNTAR FACTURA / TICKET"],
        "add_service_save_btn": ["en": "SAVE SERVICE", "de": "SERVICE SPEICHERN", "fr": "ENREGISTRER L'ENTRETIEN", "it": "SALVA TAGLIANDO", "es": "GUARDAR SERVICIO"],
        "fuel_image_not_found": ["en": "Image not found", "de": "Bild nicht gefunden", "fr": "Image introuvable", "it": "Immagine non trovata", "es": "Imagen no encontrada"],

        // ─── Setup Guide (4-step minimal wizard) ───
        "guide_main_title": ["en": "RIDECONNECT SETUP", "de": "RIDECONNECT SETUP", "fr": "CONFIGURATION RIDECONNECT", "it": "SETUP RIDECONNECT", "es": "CONFIGURACIÓN RIDECONNECT"],
        "guide_sub_0": ["en": "WELCOME TO RIDECONNECT", "de": "WILLKOMMEN BEI RIDECONNECT", "fr": "BIENVENUE SUR RIDECONNECT", "it": "BENVENUTO SU RIDECONNECT", "es": "BIENVENIDO A RIDECONNECT"],
        "guide_sub_1": ["en": "STEP 1: REQUIRED PERMISSIONS", "de": "SCHRITT 1: ERFORDERLICHE BERECHTIGUNGEN", "fr": "ÉTAPE 1 : AUTORISATIONS REQUISES", "it": "PASSO 1: AUTORIZZAZIONI RICHIESTE", "es": "PASO 1: PERMISOS REQUERIDOS"],
        "guide_sub_2": ["en": "STEP 2: CONNECT KTM TFT", "de": "SCHRITT 2: KTM TFT VERBINDEN", "fr": "ÉTAPE 2 : CONNECTER L'ÉCRAN TFT", "it": "PASSO 2: CONNETTI TFT KTM", "es": "PASO 2: CONECTAR TFT KTM"],
        "guide_sub_3": ["en": "STEP 3: READY TO RIDE", "de": "SCHRITT 3: BEREIT ZUR FAHRT", "fr": "ÉTAPE 3 : PRÊT À ROULER", "it": "PASSO 3: PRONTO A PARTIRE", "es": "PASO 3: LISTO PARA RODAR"],
        "guide_welcome_title": ["en": "Your KTM Companion", "de": "Ihr KTM-Begleiter", "fr": "Votre compagnon KTM", "it": "Il tuo compagno KTM", "es": "Tu acompañante KTM"],
        "guide_welcome_sub": ["en": "Connect your iPhone to your KTM motorcycle dashboard for seamless turn-by-turn navigation and GPS ride tracking.", "de": "Verbinden Sie Ihr iPhone mit dem KTM-Dashboard für nahtlose Abbiegenavigation und GPS-Aufzeichnung.", "fr": "Connectez votre iPhone à l'écran KTM pour un guidage virage par virage et un suivi GPS.", "it": "Collega il tuo iPhone al cruscotto KTM per navigazione passo-passo e tracciamento GPS.", "es": "Conecta tu iPhone a la pantalla KTM para navegación paso a paso y seguimiento GPS."],
        "guide_feat1_title": ["en": "Turn-by-Turn Navigation", "de": "Abbiege-Navigation", "fr": "Navigation pas à pas", "it": "Navigazione passo-passo", "es": "Navegación paso a paso"],
        "guide_feat1_sub": ["en": "Streams turn icons, distance, & ETA to TFT screen", "de": "Überträgt Abbiegepfeile, Distanz & ETA aufs Display", "fr": "Transmet flèches, distance et heure d'arrivée sur TFT", "it": "Invia frecce di direzione, distanza e orario di arrivo su TFT", "es": "Transmite flechas, distancia y hora estimada a la pantalla TFT"],
        "guide_feat2_title": ["en": "GPS Ride Tracking", "de": "GPS-Fahrtaufzeichnung", "fr": "Suivi de trajet GPS", "it": "Tracciamento GPS viaggi", "es": "Seguimiento GPS de rutas"],
        "guide_feat2_sub": ["en": "Logs ride tracks, distance, duration, & elevation stats", "de": "Protokolliert Routen, Distanz, Fahrzeit & Höhenmeter", "fr": "Enregistre itinéraires, distance, durée et dénivelé", "it": "Registra percorsi, distanza, durata e statistiche di quota", "es": "Registra rutas, distancia, duración y desnivel"],
        "guide_feat3_title": ["en": "GPX Route Import", "de": "GPX-Routen-Import", "fr": "Import d'itinéraires GPX", "it": "Importazione percorsi GPX", "es": "Importación de rutas GPX"],
        "guide_feat3_sub": ["en": "Import offline GPX maps & track motorcycle rides", "de": "GPX-Karten offline importieren und Touren abfahren", "fr": "Importez des fichiers GPX hors ligne et suivez vos parcours", "it": "Importa mappe GPX offline e segui i percorsi moto", "es": "Importa rutas GPX sin conexión y recorre tus salidas en moto"],
        "guide_perm_title": ["en": "Required Permissions", "de": "Erforderliche Berechtigungen", "fr": "Autorisations requises", "it": "Autorizzazioni richieste", "es": "Permisos requeridos"],
        "guide_perm_sub": ["en": "Grant location and notification permissions so RideConnect can calculate route guidance and log ride telemetry.", "de": "Erteilen Sie Standort- und Mitteilungsrechte, damit RideConnect Navigationsdaten berechnen und Telemetrie aufzeichnen kann.", "fr": "Accordez l'accès à la localisation et aux notifications pour le guidage et la télémétrie.", "it": "Consenti posizione e notifiche per consentire a RideConnect di guidarti e registrare i dati.", "es": "Concede permisos de ubicación y notificaciones para calcular rutas y registrar telemetría."],
        "guide_perm_loc_title": ["en": "Location Access", "de": "Standort-Zugriff", "fr": "Accès à la position", "it": "Accesso alla posizione", "es": "Acceso a la ubicación"],
        "guide_perm_loc_sub": ["en": "Calculates turn-by-turn navigation steps & records GPS tracks.", "de": "Berechnet Abbiegeschritte und zeichnet GPS-Tracks auf.", "fr": "Calcule les étapes de navigation et enregistre les traces GPS.", "it": "Calcola le svolte e registra le tracce GPS.", "es": "Calcula los giros y registra las trazas GPS."],
        "guide_perm_notif_title": ["en": "Notifications", "de": "Mitteilungen", "fr": "Notifications", "it": "Notifiche", "es": "Notificaciones"],
        "guide_perm_notif_sub": ["en": "Sends navigation arrival alerts & trip summaries.", "de": "Sendet Ankunftsmeldungen und Fahrtzusammenfassungen.", "fr": "Envoie les alertes d'arrivée et les résumés de trajet.", "it": "Invia avvisi di arrivo a destinazione e riepiloghi di viaggio.", "es": "Envía avisos de llegada y resúmenes de viaje."],
        "guide_grant_perm_btn": ["en": "GRANT PERMISSIONS", "de": "BERECHTIGUNGEN ERTEILEN", "fr": "AUTORISER LES ACCÈS", "it": "CONCEDI AUTORIZZAZIONI", "es": "CONCEDER PERMISOS"],
        "guide_conn_title": ["en": "Connect Your Motorcycle", "de": "Motorrad koppeln", "fr": "Connecter votre moto", "it": "Connetti la tua moto", "es": "Conectar tu motocicleta"],
        "guide_conn_sub": ["en": "Turn your motorcycle ignition switch ON and tap start scanning to discover and pair your TFT dashboard.", "de": "Schalten Sie die Zündung Ihres Motorrads EIN und tippen Sie auf Suche starten, um das TFT-Display zu koppeln.", "fr": "Mettez le contact de votre moto et lancez la recherche pour associer l'écran TFT.", "it": "Accendi il quadro della moto e avvia la scansione per associare il cruscotto TFT.", "es": "Enciende el contacto de tu moto y toca iniciar búsqueda para emparejar la pantalla TFT."],
        "guide_conn_status_label": ["en": "Status", "de": "Status", "fr": "État", "it": "Stato", "es": "Estado"],
        "guide_conn_connected_sub": ["en": "Dashboard connected & authenticated", "de": "Dashboard verbunden & authentifiziert", "fr": "Tableau de bord connecté et authentifié", "it": "Cruscotto connesso e autenticato", "es": "Pantalla conectada y autenticada"],
        "guide_conn_scanning_sub": ["en": "Scanning for nearby KTM screens...", "de": "Suche nach KTM-Displays in der Nähe...", "fr": "Recherche d'écrans KTM à proximité...", "it": "Scansione display KTM nelle vicinanze...", "es": "Buscando pantallas KTM cercanas..."],
        "guide_conn_tap_scan_sub": ["en": "Tap scan below to search", "de": "Tippen Sie unten auf Suchen", "fr": "Appuyez ci-dessous pour rechercher", "it": "Tocca sotto per scansionare", "es": "Toca abajo para buscar"],
        "guide_start_scan_btn": ["en": "START SCANNING FOR BIKE", "de": "SUCHE NACH BIKE STARTEN", "fr": "RECHERCHER LA MOTO", "it": "CERCA MOTO", "es": "BUSCAR MOTO"],
        "guide_ready_title": ["en": "READY TO RACE", "de": "READY TO RACE", "fr": "READY TO RACE", "it": "READY TO RACE", "es": "READY TO RACE"],
        "guide_ready_sub": ["en": "Setup complete! Search for destinations to stream turn-by-turn navigation or track your motorcycle rides.", "de": "Einrichtung abgeschlossen! Suchen Sie nach Zielen für Live-Navigation oder zeichnen Sie Ihre Touren auf.", "fr": "Configuration terminée ! Recherchez des destinations pour naviguer ou enregistrez vos sorties.", "it": "Configurazione completata! Cerca destinazioni per navigare o registra i tuoi viaggi.", "es": "¡Configuración completada! Busca destinos para navegar en tiempo real o registra tus rutas."],
        "guide_start_riding_btn": ["en": "START RIDING NOW", "de": "JETZT LOSFAHREN", "fr": "COMMENCER À ROULER", "it": "INIZIA A GUIDARE", "es": "COMENZAR A RODAR"],
        "guide_prev_btn": ["en": "PREVIOUS", "de": "ZURÜCK", "fr": "PRÉCÉDENT", "it": "PRECEDENTE", "es": "ANTERIOR"],
        "guide_next_btn": ["en": "NEXT STEP", "de": "NÄCHSTER SCHRITT", "fr": "ÉTAPE SUIVANTE", "it": "PROSSIMO PASSO", "es": "SIGUIENTE PASO"],

        // ─── Parked Location Card ───
        "parked_title": ["en": "LAST RECORDED POSITION", "de": "LETZTER PARKSTANDORT", "fr": "DERNIÈRE POSITION CONNUE", "it": "ULTIMA POSIZIONE REGISTRATA", "es": "ÚLTIMA POSICIÓN REGISTRADA"],
        "parked_badge": ["en": "PARKED", "de": "GEPARKT", "fr": "GARÉ", "it": "PARCHEGGIATA", "es": "APARCADA"],
        "parked_walk_btn": ["en": "WALK TO BIKE", "de": "ZUM MOTORRAD GEHEN", "fr": "REJOINDRE LA MOTO", "it": "RAGGIUNGI A PIEDI", "es": "IR A LA MOTO"],

        // ─── Simulator HUD ───
        "sim_title": ["en": "NAVIGATION SIMULATOR", "de": "NAVIGATIONS-SIMULATOR", "fr": "SIMULATEUR DE NAVIGATION", "it": "SIMULATORE DI NAVIGAZIONE", "es": "SIMULADOR DE NAVEGACIÓN"],
        "sim_paused": ["en": "PAUSED", "de": "PAUSIERT", "fr": "EN PAUSE", "it": "IN PAUSA", "es": "PAUSADO"],
        "sim_running": ["en": "RUNNING", "de": "LÄUFT", "fr": "EN COURS", "it": "IN ESECUZIONE", "es": "EN CURSO"],
        "sim_speed_label": ["en": "SPEED", "de": "TEMPO", "fr": "VITESSE", "it": "VELOCITÀ", "es": "VELOCIDAD"],
        "sim_resume": ["en": "RESUME", "de": "FORTSETZEN", "fr": "REPRENDRE", "it": "RIPRENDI", "es": "REANUDAR"],
        "sim_pause": ["en": "PAUSE", "de": "PAUSE", "fr": "PAUSE", "it": "PAUSA", "es": "PAUSA"],
        "sim_next_turn": ["en": "NEXT TURN", "de": "NÄCHSTER ABBIEGER", "fr": "PROCHAIN VIRAGE", "it": "PROSSIMA SVOLTA", "es": "PRÓXIMO GIRO"],

        // ─── Onboarding ───
        "onboarding_lang_title": ["en": "Choose Language", "de": "Sprache wählen", "fr": "Choisir la langue", "it": "Scegli la lingua", "es": "Elige el idioma"],
        "onboarding_lang_sub": ["en": "Select your preferred language for navigation, telemetry, and squad rides.", "de": "Wählen Sie Ihre bevorzugte Sprache für Navigation, Telemetrie und Gruppenfahrten.", "fr": "Sélectionnez votre langue pour la navigation, la télémétrie et les trajets.", "it": "Seleziona la tua lingua preferita per navigazione, telemetria e viaggi di gruppo.", "es": "Selecciona tu idioma preferido para navegación, telemetría y rutas en grupo."],
        "ktm_connectivity": ["en": "KTM CONNECTIVITY", "de": "KTM KONNEKTIVITÄT", "fr": "CONNECTIVITÉ KTM", "it": "CONNETTIVITÀ KTM", "es": "CONECTIVIDAD KTM"],
        "ble_tft_link": ["en": "BLE TFT Link", "de": "BLE TFT-Verbindung", "fr": "Liaison BLE TFT", "it": "Collegamento BLE TFT", "es": "Enlace BLE TFT"],
        "ble_tft_link_sub": ["en": "Mirror turn directions & speed straight to your KTM bike", "de": "Abbiegehinweise & Tempo direkt auf Ihr KTM-Display übertragen", "fr": "Flèches de virage et vitesse directement sur l'écran KTM", "it": "Frecce di svolta e velocità direttamente sul display KTM", "es": "Indicaciones de giro y velocidad directo en la pantalla KTM"],
        "ble_conn_desc": ["en": "Wirelessly bridge your iPhone with the KTM motorcycle cockpit to broadcast live turn-by-turn guidance and retrieve ECU telemetry.", "de": "Verbinden Sie Ihr iPhone kabellos mit dem KTM-Cockpit, um Abbiegeanweisungen zu übertragen und Telemetrie abzurufen.", "fr": "Connectez sans fil votre iPhone au cockpit KTM pour diffuser le guidage et la télémétrie.", "it": "Collega senza fili il tuo iPhone al cruscotto KTM per trasmettere indicazioni e telemetria.", "es": "Conecta tu iPhone sin cables al cuadro KTM para emitir indicaciones y telemetría."],
        "smart_nav": ["en": "Smart Navigation", "de": "Intelligente Navigation", "fr": "Navigation intelligente", "it": "Navigazione intelligente", "es": "Navegación inteligente"],
        "smart_nav_sub": ["en": "Real-time rerouting, speed alerts & turn-by-turn vectors", "de": "Echtzeit-Neuberechnung, Tempowarnungen & Abbiegevektoren", "fr": "Recalcul en temps réel, alertes de vitesse et guidage", "it": "Ricalcolo in tempo reale, avvisi di velocità e vettori di svolta", "es": "Recálculo en tiempo real, alertas de velocidad e indicaciones"],
        "smart_nav_desc": ["en": "Calculate fast motorcycle routes, monitor live riding speeds, and follow high-contrast lane arrows tailored for motorcyclists.", "de": "Berechnen Sie schnelle Motorradrouten, überwachen Sie das Tempo und folgen Sie kontrastreichen Spurführungspfeilen.", "fr": "Calculez des itinéraires moto rapides, surveillez la vitesse et suivez des flèches claires.", "it": "Calcola percorsi moto veloci, monitora la velocità e segui chiare frecce di corsia.", "es": "Calcula rutas rápidas en moto, controla la velocidad y sigue flechas de carril claras."],
        "gpx_tracker": ["en": "GPX Tracker", "de": "GPX-Tracker", "fr": "Traceur GPX", "it": "Tracciatore GPX", "es": "Rastreador GPX"],
        "gpx_tracker_sub": ["en": "Record GPS routes & import offline GPX motorcycle tracks", "de": "GPS-Routen aufzeichnen & Offline-GPX-Tracks importieren", "fr": "Enregistrez des trajets GPS et importez des traces GPX", "it": "Registra percorsi GPS e importa tracce GPX offline", "es": "Graba rutas GPS e importa tracks GPX sin conexión"],
        "select_bike_title": ["en": "SELECT MOTORCYCLE", "de": "MOTORRAD AUSWÄHLEN", "fr": "SÉLECTIONNER LA MOTO", "it": "SELEZIONA MOTO", "es": "SELECCIONAR MOTOCICLETA"],
        "select_bike_sub": ["en": "Choose your KTM machine to tune dashboard parameters and vehicle specs.", "de": "Wählen Sie Ihr KTM-Modell zur optimalen Abstimmung von Dashboard und Spezifikationen.", "fr": "Choisissez votre machine KTM pour régler les paramètres du tableau de bord.", "it": "Scegli la tua moto KTM per ottimizzare parametri del cruscotto e specifiche.", "es": "Elige tu máquina KTM para ajustar parámetros de la pantalla y especificaciones."],
        "bike_desc_duke_390": ["en": "Naked streetfighter", "de": "Naked Streetfighter", "fr": "Streetfighter naked", "it": "Naked streetfighter", "es": "Streetfighter naked"],
        "bike_desc_adv_390": ["en": "Adventure touring & dual-sport", "de": "Adventure-Touring & Dual-Sport", "fr": "Tourisme aventure et double usage", "it": "Adventure touring e dual-sport", "es": "Aventura touring y doble propósito"],
        "bike_desc_duke_250": ["en": "Lightweight corner rocket", "de": "Leichtes Kurven-Rakete", "fr": "Fusée de virage légère", "it": "Razzo leggero da curve", "es": "Cohete ligero para curvas"],
        "bike_desc_adv_250": ["en": "Accessible lightweight travel", "de": "Leichte Reiseenduro", "fr": "Voyage léger et accessible", "it": "Viaggio leggero e accessibile", "es": "Viaje ligero y accesible"],
        "badge_selected": ["en": "SELECTED", "de": "AUSGEWÄHLT", "fr": "SÉLECTIONNÉ", "it": "SELEZIONATO", "es": "SELECCIONADO"],
        "chart_value_label": ["en": "VALUE", "de": "WERT", "fr": "VALEUR", "it": "VALORE", "es": "VALOR"],
        "chart_time_label": ["en": "TIME", "de": "ZEIT", "fr": "TEMPS", "it": "TEMPO", "es": "TIEMPO"],
        "chart_max_label": ["en": "MAX", "de": "MAX", "fr": "MAX", "it": "MAX", "es": "MÁX"],
        "splash_loading_text": ["en": "LOADING YOUR JOURNEY", "de": "IHRE FAHRT WIRD GELADEN", "fr": "CHARGEMENT DE VOTRE TRAJET", "it": "CARICAMENTO DEL TUO VIAGGIO", "es": "CARGANDO TU VIAJE"]
    ]
    
    public func tr(_ key: String) -> String {
        if let langDict = LanguageManager.translations[key] {
            return langDict[currentLanguage] ?? langDict["en"] ?? key
        }
        return key
    }
}

// Global localization helper
public func KTMString(_ key: String) -> String {
    LanguageManager.shared.tr(key)
}
