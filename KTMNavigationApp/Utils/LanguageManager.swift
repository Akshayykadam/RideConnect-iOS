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
        // Common / Actions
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
        "ready_to_race": ["en": "READY TO RACE", "de": "READY TO RACE", "fr": "READY TO RACE", "it": "READY TO RACE", "es": "READY TO RACE"],

        // Tabs
        "tab_dash": ["en": "DASH", "de": "DASHBOARD", "fr": "BORD", "it": "DASH", "es": "PANEL"],
        "tab_nav": ["en": "NAV", "de": "NAV", "fr": "NAV", "it": "NAV", "es": "NAV"],
        "tab_rides": ["en": "RIDES", "de": "FAHRTEN", "fr": "TRAJETS", "it": "VIAGGI", "es": "VIAJES"],
        "tab_fuel": ["en": "FUEL", "de": "TANKEN", "fr": "CARBURANT", "it": "CARBURANTE", "es": "COMBUSTIBLE"],
        "tab_settings": ["en": "SETTINGS", "de": "EINSTELLUNGEN", "fr": "RÉGLAGES", "it": "IMPOSTAZIONI", "es": "AJUSTES"],

        // Onboarding
        "onboarding_lang_title": ["en": "SELECT LANGUAGE", "de": "SPRACHE WÄHLEN", "fr": "CHOISIR LA LANGUE", "it": "SCEGLI LA LINGUA", "es": "SELECCIONAR IDIOMA"],
        "onboarding_lang_sub": ["en": "Choose your preferred interface language for RideConnect.", "de": "Wählen Sie Ihre bevorzugte Sprache für RideConnect.", "fr": "Choisissez votre langue d'interface préférée pour RideConnect.", "it": "Seleziona la lingua dell'interfaccia per RideConnect.", "es": "Elige tu idioma de interfaz preferido para RideConnect."],
        "setup_guide": ["en": "SETUP GUIDE", "de": "SETUP ANLEITUNG", "fr": "GUIDE DE CONFIGURATION", "it": "GUIDA CONFIGURAZIONE", "es": "GUÍA DE CONFIGURACIÓN"],
        "ktm_connectivity": ["en": "KTM CONNECTIVITY", "de": "KTM KONNEKTIVITÄT", "fr": "CONNECTIVITÉ KTM", "it": "CONNETTIVITÀ KTM", "es": "CONECTIVIDAD KTM"],
        "ble_tft_link": ["en": "BLE TFT LINK", "de": "BLE TFT VERBINDUNG", "fr": "LIAISON TFT BLE", "it": "COLLEGAMENTO TFT BLE", "es": "ENLACE TFT BLE"],
        "ble_tft_link_sub": ["en": "Pairs seamlessly with KTM motorcycle dashboard.", "de": "Nahtlose Kopplung mit dem KTM Motorrad-Dashboard.", "fr": "Connexion fluide avec le tableau de bord KTM.", "it": "Associazione perfetta con il cruscotto della moto KTM.", "es": "Vinculación fluida con el panel de instrumentos KTM."],
        "smart_nav": ["en": "SMART NAVIGATION", "de": "INTELLIGENTE NAVIGATION", "fr": "NAVIGATION INTELLIGENTE", "it": "NAVIGAZIONE SMART", "es": "NAVEGACIÓN INTELIGENTE"],
        "smart_nav_sub": ["en": "Streams turn icons, distance, & ETA directly to screen.", "de": "Überträgt Abbiegehinweise, Distanz & Ankunftszeit direkt aufs Display.", "fr": "Diffuse les flèches de virage, la distance et l'heure d'arrivée.", "it": "Trasmette indicazioni di svolta, distanza e orario di arrivo.", "es": "Transmite flechas de giro, distancia y hora estimada."],
        "gpx_tracker": ["en": "GPX ROUTE TRACKER", "de": "GPX ROUTEN-TRACKER", "fr": "SUIVI D'ITINÉRAIRE GPX", "it": "TRACCIATORE PERCORSI GPX", "es": "RASTREADOR DE RUTAS GPX"],
        "gpx_tracker_sub": ["en": "Import offline GPX routes & record your rides.", "de": "GPX-Routen offline importieren & Fahrten aufzeichnen.", "fr": "Importez des trajets GPX hors ligne et enregistrez vos trajets.", "it": "Importa percorsi GPX offline e registra i tuoi viaggi.", "es": "Importa rutas GPX sin conexión y registra tus viajes."],
        "ble_conn_desc": ["en": "Connect your iPhone with the KTM TFT screen via Bluetooth Low Energy for real-time navigation updates while riding.", "de": "Verbinden Sie Ihr iPhone über Bluetooth Low Energy mit dem KTM TFT-Display für Navigationsdaten in Echtzeit.", "fr": "Connectez votre iPhone à l'écran TFT KTM via Bluetooth Low Energy pour un guidage en temps réel pendant la conduite.", "it": "Collega il tuo iPhone allo schermo TFT KTM tramite Bluetooth Low Energy per aggiornamenti in tempo reale.", "es": "Conecta tu iPhone con la pantalla TFT KTM mediante Bluetooth Low Energy para navegación en tiempo real."],
        "smart_nav_desc": ["en": "Get turn-by-turn direction arrows, remaining distance, and estimated arrival time on your motorcycle display.", "de": "Erhalten Sie Abbiegepfeile, Reststrecke und geschätzte Ankunftszeit auf Ihrem Motorraddisplay.", "fr": "Recevez les indications de virage, la distance restante et l'estimation d'arrivée sur votre écran moto.", "it": "Visualizza frecce di direzione, distanza rimanente e orario di arrivo stimato sul display della tua moto.", "es": "Obtén flechas de dirección paso a paso, distancia restante y hora estimada de llegada en la pantalla de tu moto."],
        "select_bike_title": ["en": "SELECT YOUR KTM MOTORCYCLE", "de": "WÄHLEN SIE IHR KTM MOTORRAD", "fr": "SÉLECTIONNEZ VOTRE MOTO KTM", "it": "SELEZIONA LA TUA MOTO KTM", "es": "SELECCIONA TU MOTOCICLETA KTM"],
        "select_bike_sub": ["en": "Choose your model to customize RideConnect for your motorcycle.", "de": "Wählen Sie Ihr Modell, um RideConnect optimal an Ihr Motorrad anzupassen.", "fr": "Sélectionnez votre modèle pour adapter RideConnect à votre moto.", "it": "Scegli il tuo modello per personalizzare RideConnect per la tua moto.", "es": "Elige tu modelo para personalizar RideConnect para tu motocicleta."],

        // Dashboard & Telemetry
        "dash_title": ["en": "DASHBOARD", "de": "DASHBOARD", "fr": "TABLEAU DE BORD", "it": "CRUSCOTTO", "es": "PANEL"],
        "dash_subtitle": ["en": "Live telemetry & companion motorcycle controls", "de": "Live-Telemetrie & Begleiter-Steuerung", "fr": "Télémétrie en direct et contrôles moto", "it": "Telemetria in tempo reale e controlli", "es": "Telemetría en directo y controles"],
        "dash_bike_status_connected": ["en": "CONNECTED TO BIKE", "de": "MIT MOTORRAD VERBUNDEN", "fr": "CONNECTÉ À LA MOTO", "it": "CONNESSO ALLA MOTO", "es": "CONECTADO A LA MOTO"],
        "dash_bike_status_disconnected": ["en": "DISCONNECTED", "de": "NICHT VERBUNDEN", "fr": "DÉCONNECTÉ", "it": "DISCONNESSO", "es": "DESCONECTADO"],
        "dash_quick_nav": ["en": "START NAVIGATION", "de": "NAVIGATION STARTEN", "fr": "DÉMARRER NAVIGATION", "it": "AVVIA NAVIGAZIONE", "es": "INICIAR NAVEGACIÓN"],
        "dash_quick_rides": ["en": "RECORD RIDE", "de": "FAHRT AUFZEICHNEN", "fr": "ENREGISTRER TRAJET", "it": "REGISTRA VIAGGIO", "es": "REGISTRAR RUTA"],
        "dash_quick_fuel": ["en": "FUEL LOG", "de": "TANK-LOGBUCH", "fr": "CARBURANT", "it": "REGISTRO CARBURANTE", "es": "COMBUSTIBLE"],
        "dash_quick_squad": ["en": "RIDER SQUAD", "de": "RIDER SQUAD", "fr": "RIDER SQUAD", "it": "RIDER SQUAD", "es": "RIDER SQUAD"],
        "dash_telemetry_title": ["en": "LIVE TELEMETRY", "de": "LIVE-TELEMETRIE", "fr": "TÉLÉMÉTRIE EN DIRECT", "it": "TELEMETRIA LIVE", "es": "TELEMETRÍA EN VIVO"],
        "dash_speed": ["en": "SPEED", "de": "GESCHWINDIGKEIT", "fr": "VITESSE", "it": "VELOCITÀ", "es": "VELOCIDAD"],
        "dash_rpm": ["en": "ENGINE RPM", "de": "DREHZAHL", "fr": "RÉGIME MOTEUR", "it": "GIRI MOTORE", "es": "RPM DEL MOTOR"],
        "dash_gear": ["en": "GEAR", "de": "GANG", "fr": "RAPPORT", "it": "MARCIA", "es": "MARCHA"],
        "dash_battery": ["en": "BATTERY", "de": "BATTERIE", "fr": "BATTERIE", "it": "BATTERIA", "es": "BATERÍA"],
        "dash_odometer": ["en": "ODOMETER", "de": "GESAMT-KM", "fr": "KILOMÉTRAGE", "it": "CHILOMETRAGGIO", "es": "KILOMETRAJE"],
        "dash_trip_a": ["en": "TRIP A", "de": "TRIP A", "fr": "TRIP A", "it": "TRIP A", "es": "TRIP A"],
        "dash_trip_b": ["en": "TRIP B", "de": "TRIP B", "fr": "TRIP B", "it": "TRIP B", "es": "TRIP B"],
        "dash_lean_angle": ["en": "LEAN ANGLE", "de": "SCHRÄGLAGE", "fr": "ANGLE D'INCLINAISON", "it": "ANGOLO DI PIEGA", "es": "ÁNGULO DE INCLINACIÓN"],
        "dash_max_lean": ["en": "MAX LEAN", "de": "MAX. SCHRÄGLAGE", "fr": "MAX INCLINAISON", "it": "MAX PIEGA", "es": "MÁX. INCLINACIÓN"],
        "dash_find_my_bike": ["en": "FIND MY BIKE", "de": "BIKE FINDEN", "fr": "LOCALISER LA MOTO", "it": "TROVA LA MOTO", "es": "BUSCAR MI MOTO"],
        "dash_parked_at": ["en": "Last parked at:", "de": "Zuletzt geparkt:", "fr": "Dernier stationnement :", "it": "Ultimo parcheggio:", "es": "Aparcada por última vez:"],

        // Connection
        "conn_title": ["en": "KTM CONNECTIVITY", "de": "KTM KONNEKTIVITÄT", "fr": "CONNECTIVITÉ KTM", "it": "CONNETTIVITÀ KTM", "es": "CONECTIVIDAD KTM"],
        "conn_subtitle": ["en": "Bluetooth Low Energy link to your motorcycle TFT display", "de": "Bluetooth Low Energy Verbindung zum TFT-Display", "fr": "Liaison Bluetooth Low Energy avec l'écran TFT", "it": "Collegamento Bluetooth Low Energy allo schermo TFT", "es": "Enlace Bluetooth Low Energy con la pantalla TFT"],
        "conn_status_searching": ["en": "Scanning for nearby KTM bikes…", "de": "Suche nach KTM Motorrädern…", "fr": "Recherche de motos KTM à proximité…", "it": "Ricerca moto KTM nelle vicinanze…", "es": "Buscando motocicletas KTM cercanas…"],
        "conn_status_connected": ["en": "Connected & Synchronized", "de": "Verbunden & Synchronisiert", "fr": "Connecté et synchronisé", "it": "Connesso e sincronizzato", "es": "Conectado y sincronizado"],
        "conn_status_disconnected": ["en": "Not Connected", "de": "Nicht verbunden", "fr": "Non connecté", "it": "Non connesso", "es": "Desconectado"],
        "conn_scan_bikes": ["en": "SCAN FOR BIKES", "de": "NACH BIKES SUCHEN", "fr": "RECHERCHER DES MOTOS", "it": "CERCA MOTO", "es": "BUSCAR MOTOS"],
        "conn_stop_scan": ["en": "STOP SCANNING", "de": "SUCHE STOPPEN", "fr": "ARRÊTER LA RECHERCHE", "it": "INTERROMPI SCANSIONE", "es": "DETENER BÚSQUEDA"],
        "conn_nearby_bikes": ["en": "DISCOVERED MOTORCYCLES", "de": "GEFUNDENE MOTORRÄDER", "fr": "MOTOS DÉTECTÉES", "it": "MOTO RILEVATE", "es": "MOTOCICLETAS DETECTADAS"],
        "conn_paired_bikes": ["en": "MY MOTORCYCLE", "de": "MEIN MOTORRAD", "fr": "MA MOTO", "it": "LA MIA MOTO", "es": "MI MOTOCICLETA"],
        "conn_btn_connect": ["en": "CONNECT", "de": "VERBINDEN", "fr": "CONNECTER", "it": "CONNETTI", "es": "CONECTAR"],
        "conn_btn_disconnect": ["en": "DISCONNECT", "de": "TRENNEN", "fr": "DÉCONNECTER", "it": "DISCONNETTI", "es": "DESCONECTAR"],
        "conn_btn_forget": ["en": "FORGET DEVICE", "de": "GERÄT ENTFERNEN", "fr": "OUBLIER L'APPAREIL", "it": "DIMENTICA DISPOSITIVO", "es": "OLVIDAR DISPOSITIVO"],

        // Navigation
        "nav_title": ["en": "NAVIGATION", "de": "NAVIGATION", "fr": "NAVIGATION", "it": "NAVIGAZIONE", "es": "NAVEGACIÓN"],
        "nav_search_hint": ["en": "Search destination or drop pin…", "de": "Ziel suchen oder Stecknadel setzen…", "fr": "Rechercher une destination…", "it": "Cerca destinazione…", "es": "Buscar destino o marcar…"],
        "nav_saved_places": ["en": "SAVED PLACES", "de": "GESPEICHERTE ORTE", "fr": "LIEUX ENREGISTRÉS", "it": "LUOGHI SALVATI", "es": "LUGARES GUARDADOS"],
        "nav_place_home": ["en": "Home", "de": "Zuhause", "fr": "Domicile", "it": "Casa", "es": "Casa"],
        "nav_place_work": ["en": "Work", "de": "Arbeit", "fr": "Travail", "it": "Lavoro", "es": "Trabajo"],
        "nav_gpx_import_title": ["en": "GPX ROUTE IMPORTER", "de": "GPX ROUTEN-IMPORTER", "fr": "IMPORTATEUR GPX", "it": "IMPORTATORE GPX", "es": "IMPORTADOR GPX"],
        "nav_start_navigation": ["en": "START NAVIGATION", "de": "NAVIGATION STARTEN", "fr": "DÉMARRER LA NAVIGATION", "it": "AVVIA NAVIGAZIONE", "es": "INICIAR NAVEGACIÓN"],
        "nav_stop_navigation": ["en": "END NAVIGATION", "de": "NAVIGATION BEENDEN", "fr": "ARRÊTER LA NAVIGATION", "it": "TERMINA NAVIGAZIONE", "es": "FINALIZAR NAVEGACIÓN"],
        "nav_recalculating": ["en": "Recalculating route", "de": "Route wird neu berechnet", "fr": "Recalcul de l'itinéraire", "it": "Ricalcolo del percorso", "es": "Recalculando ruta"],
        "nav_arrived": ["en": "You have arrived at your destination", "de": "Sie haben Ihr Ziel erreicht", "fr": "Vous êtes arrivé à destination", "it": "Sei arrivato a destinazione", "es": "Has llegado a tu destino"],
        "nav_eta": ["en": "ETA", "de": "ANKUNFT", "fr": "ARRIVÉE", "it": "ARRIVO", "es": "LLEGADA"],
        "nav_remaining_dist": ["en": "REMAINING", "de": "RESTSTRECKE", "fr": "RESTANT", "it": "RIMANENTE", "es": "RESTANTE"],
        "nav_remaining_time": ["en": "TIME", "de": "RESTZEIT", "fr": "TEMPS", "it": "TEMPO", "es": "TIEMPO"],

        // Rides
        "rides_title": ["en": "RIDE RECORDER", "de": "FAHRTEN-RECORDER", "fr": "ENREGISTREUR DE TRAJETS", "it": "REGISTRATORE VIAGGI", "es": "GRABADOR DE VIAJES"],
        "rides_subtitle": ["en": "Track routes, max lean angles & telemetry", "de": "Routen, Schräglagen & Telemetrie aufzeichnen", "fr": "Suivez vos itinéraires et angles d'inclinaison", "it": "Traccia percorsi e angoli di piega", "es": "Registra rutas e inclinación máxima"],
        "rides_start_recording": ["en": "START RECORDING", "de": "AUFNAHME STARTEN", "fr": "DÉMARRER ENREGISTREMENT", "it": "AVVIA REGISTRAZIONE", "es": "INICIAR GRABACIÓN"],
        "rides_pause_recording": ["en": "PAUSE", "de": "PAUSE", "fr": "PAUSE", "it": "PAUSA", "es": "PAUSA"],
        "rides_resume_recording": ["en": "RESUME", "de": "FORTSETZEN", "fr": "REPRENDRE", "it": "RIPRENDI", "es": "REANUDAR"],
        "rides_stop_recording": ["en": "FINISH RIDE", "de": "FAHRT BEENDEN", "fr": "TERMINER TRAJET", "it": "TERMINA VIAGGIO", "es": "FINALIZAR RUTA"],
        "rides_save_ride": ["en": "SAVE RIDE", "de": "FAHRT SPEICHERN", "fr": "ENREGISTRER LE TRAJET", "it": "SALVA VIAGGIO", "es": "GUARDAR RUTA"],
        "rides_discard_ride": ["en": "DISCARD", "de": "VERWERFEN", "fr": "IGNORER", "it": "ELIMINA", "es": "DESCARTAR"],
        "rides_no_rides_recorded": ["en": "No Recorded Rides Yet", "de": "Noch keine Fahrten aufgezeichnet", "fr": "Aucun trajet enregistré", "it": "Nessun viaggio registrato", "es": "Aún no hay rutas grabadas"],
        "rides_stat_distance": ["en": "DISTANCE", "de": "DISTANZ", "fr": "DISTANCE", "it": "DISTANZA", "es": "DISTANCIA"],
        "rides_stat_duration": ["en": "DURATION", "de": "DAUER", "fr": "DURÉE", "it": "DURATA", "es": "DURACIÓN"],
        "rides_stat_avg_speed": ["en": "AVG SPEED", "de": "DURCHSCHNITT", "fr": "VIT. MOYENNE", "it": "VEL. MEDIA", "es": "VEL. MEDIA"],
        "rides_stat_max_speed": ["en": "MAX SPEED", "de": "MAX. TEMPO", "fr": "VIT. MAX", "it": "VEL. MAX", "es": "VEL. MÁX"],
        "rides_stat_max_lean": ["en": "MAX LEAN", "de": "MAX. SCHRÄGLAGE", "fr": "MAX INCLINAISON", "it": "MAX PIEGA", "es": "MÁX. INCLINACIÓN"],
        "rides_export_gpx": ["en": "EXPORT GPX", "de": "GPX EXPORTIEREN", "fr": "EXPORTER GPX", "it": "ESPORTA GPX", "es": "EXPORTAR GPX"],

        // Fuel
        "fuel_title": ["en": "FUEL & RANGE", "de": "TANKEN & REICHWEITE", "fr": "CARBURANT ET AUTONOMIE", "it": "CARBURANTE E AUTONOMIA", "es": "COMBUSTIBLE Y AUTONOMÍA"],
        "fuel_subtitle": ["en": "Smart consumption analytics & refill log", "de": "Intelligente Verbrauchsanalyse & Tankbuch", "fr": "Consommation intelligente et carnet de pleins", "it": "Analisi consumi e registro rifornimenti", "es": "Consumo inteligente y registro de repostajes"],
        "fuel_tank_level": ["en": "ESTIMATED FUEL LEVEL", "de": "GESCHÄTZTER TANKSTAND", "fr": "NIVEAU ESTIMÉ DU RÉSERVOIR", "it": "LIVELLO SERBATOIO STIMATO", "es": "NIVEL ESTIMADO DEL DEPÓSITO"],
        "fuel_estimated_range": ["en": "ESTIMATED RANGE", "de": "RESTREICHWEITE", "fr": "AUTONOMIE ESTIMÉE", "it": "AUTONOMIA STIMATA", "es": "AUTONOMÍA ESTIMADA"],
        "fuel_log_refill": ["en": "LOG REFILL", "de": "TANKEN EINTRAGEN", "fr": "AJOUTER UN PLEIN", "it": "AGGIUNGI RIFORNIMENTO", "es": "REGISTRAR REPOSTAJE"],
        "fuel_avg_consumption": ["en": "AVG CONSUMPTION", "de": "DURCHSCHNITTSVERBRAUCH", "fr": "CONSOMMATION MOYENNE", "it": "CONSUMO MEDIO", "es": "CONSUMO MEDIO"],
        "fuel_refill_history": ["en": "REFILL HISTORY", "de": "TANK-HISTORIE", "fr": "HISTORIQUE DES PLEINS", "it": "CRONOLOGIA RIFORNIMENTI", "es": "HISTORIAL DE REPOSTAJES"],
        "fuel_no_refills": ["en": "No Fuel Logs Yet", "de": "Noch keine Tankeinträge vorhanden", "fr": "Aucun plein enregistré", "it": "Nessun rifornimento registrato", "es": "Sin repostajes registrados"],

        // Squad
        "squad_title": ["en": "KTM RIDER SQUAD", "de": "KTM RIDER SQUAD", "fr": "KTM RIDER SQUAD", "it": "KTM RIDER SQUAD", "es": "KTM RIDER SQUAD"],
        "squad_subtitle": ["en": "Real-time group radar, emergency SOS & intercom cues", "de": "Echtzeit-Gruppenradar, Notruf SOS & Intercom-Hinweise", "fr": "Radar de groupe en temps réel, SOS d'urgence et intercom", "it": "Radar di gruppo in tempo reale, SOS di emergenza e interfono", "es": "Radar grupal en tiempo real, SOS de emergencia e intercom"],
        "squad_create_btn": ["en": "CREATE SQUAD", "de": "SQUAD ERSTELLEN", "fr": "CRÉER UNE SQUAD", "it": "CREA SQUAD", "es": "CREAR SQUAD"],
        "squad_join_btn": ["en": "JOIN SQUAD", "de": "SQUAD BEITRETEN", "fr": "REJOINDRE UNE SQUAD", "it": "UNISCITI A SQUAD", "es": "UNIRSE A SQUAD"],
        "squad_active_squad": ["en": "ACTIVE SQUAD", "de": "AKTIVE SQUAD", "fr": "SQUAD ACTIVE", "it": "SQUAD ATTIVA", "es": "SQUAD ACTIVA"],
        "squad_sos_alert": ["en": "EMERGENCY SOS", "de": "NOTRUF SOS", "fr": "URGENCE SOS", "it": "SOS DI EMERGENZA", "es": "EMERGENCIA SOS"],
        "squad_sos_btn": ["en": "SEND SOS ALERT", "de": "SOS-ALARM SENDEN", "fr": "ENVOYER ALERTE SOS", "it": "INVIA ALLARME SOS", "es": "ENVIAR ALERTA SOS"],
        "squad_regroup_alert": ["en": "Leader requested regroup", "de": "Leader bittet um Neugruppierung", "fr": "Le leader demande un regroupement", "it": "Il leader ha richiesto il ricompattamento", "es": "El líder solicitó reagrupamiento"],
        "squad_gap_alert": ["en": "You are falling behind the squad", "de": "Du fällst hinter die Gruppe zurück", "fr": "Vous prenez du retard sur la Squad", "it": "Stai rimanendo indietro rispetto al gruppo", "es": "Te estás quedando atrás del grupo"],
        "squad_connected": ["en": "Connected to KTM Squad", "de": "Mit KTM Squad verbunden", "fr": "Connecté à la Squad KTM", "it": "Connesso a KTM Squad", "es": "Conectado a KTM Squad"],
        "squad_disconnected": ["en": "Disconnected from Squad", "de": "Verbindung zu Squad getrennt", "fr": "Déconnecté de la Squad", "it": "Disconnesso dalla Squad", "es": "Desconectado de la Squad"],
        "squad_leave_squad": ["en": "LEAVE SQUAD", "de": "SQUAD VERLASSEN", "fr": "QUITTER LA SQUAD", "it": "LASCIA LA SQUAD", "es": "SALIR DE LA SQUAD"],

        // Settings
        "settings_title": ["en": "SETTINGS", "de": "EINSTELLUNGEN", "fr": "RÉGLAGES", "it": "IMPOSTAZIONI", "es": "AJUSTES"],
        "settings_sub": ["en": "Configure Bluetooth, units, and companion telemetry.", "de": "Bluetooth, Einheiten und Begleiter-Telemetrie konfigurieren.", "fr": "Configurer le Bluetooth, les unités et la télémétrie.", "it": "Configura Bluetooth, unità e telemetria del veicolo.", "es": "Configurar Bluetooth, unidades y telemetría de acompañamiento."],
        "settings_section_localization": ["en": "LOCALIZATION", "de": "SPRACHE & REGION", "fr": "LANGUE ET RÉGION", "it": "LINGUA E REGIONE", "es": "IDIOMA Y REGIÓN"],
        "settings_language_title": ["en": "App Language", "de": "App-Sprache", "fr": "Langue de l'application", "it": "Lingua dell'app", "es": "Idioma de la aplicación"],
        "settings_language_sub": ["en": "Change interface language", "de": "Benutzeroberflächensprache ändern", "fr": "Changer la langue de l'interface", "it": "Cambia la lingua dell'interfaccia", "es": "Cambiar el idioma de la interfaz"],
        "settings_select_lang_dialog": ["en": "SELECT APP LANGUAGE", "de": "SPRACHE AUSWÄHLEN", "fr": "SÉLECTIONNER LA LANGUE", "it": "SELEZIONA LINGUA", "es": "SELECCIONAR IDIOMA"],
        "settings_section_bluetooth": ["en": "BLUETOOTH", "de": "BLUETOOTH", "fr": "BLUETOOTH", "it": "BLUETOOTH", "es": "BLUETOOTH"],
        "settings_auto_reconnect": ["en": "Auto Reconnect", "de": "Autom. Wiederverbindung", "fr": "Reconnexion auto", "it": "Riconnessione automatica", "es": "Reconexión automática"],
        "settings_section_navigation": ["en": "NAVIGATION", "de": "NAVIGATION", "fr": "NAVIGATION", "it": "NAVIGAZIONE", "es": "NAVEGACIÓN"],
        "settings_voice_guidance": ["en": "Voice Guidance", "de": "Sprachführung", "fr": "Guidage vocal", "it": "Guida vocale", "es": "Guía por voz"],
        "settings_metric_units": ["en": "Metric Units", "de": "Metrische Einheiten", "fr": "Unités métriques", "it": "Unità metriche", "es": "Unidades métricas"],
        "settings_section_about": ["en": "ABOUT", "de": "ÜBER DIE APP", "fr": "À PROPOS", "it": "INFORMAZIONI", "es": "ACERCA DE"],
        "settings_help_support": ["en": "Help & Support", "de": "Hilfe & Support", "fr": "Aide et support", "it": "Aiuto e supporto", "es": "Ayuda y soporte"]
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
