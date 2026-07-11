import Foundation
import HealthKit
import Combine  // necesario para @Published / ObservableObject

/// ✨ INYECTADO: mantiene la app del Apple Watch DESPIERTA durante la ronda.
///
/// Problema que resuelve: una app normal de watchOS se suspende a los pocos
/// segundos de bajar la muñeca / apagarse la pantalla. Cuando eso pasa, el
/// `WCSession` deja de recibir actualizaciones del iPhone y, al volver a
/// levantar la muñeca, el reloj muestra datos viejos o "Esperando ronda…".
///
/// Solución estándar de las apps de golf/fitness: arrancar una
/// `HKWorkoutSession` (sesión de entrenamiento) mientras la ronda está
/// activa. Mientras la sesión vive, el sistema mantiene la app en primer
/// plano, con "always-on" en la pantalla y recibiendo datos de forma
/// continua — igual que Workout/Actividad. Al terminar la ronda se cierra la
/// sesión y la app vuelve a comportarse normal (se puede suspender).
///
/// Requiere configuración manual en Xcode (capability HealthKit + Background
/// Mode "Workout processing" + strings de uso en Info) — ver
/// WATCH_KEEPALIVE_SETUP.md en la raíz de paragon-app. Si esa config falta,
/// este manager falla en silencio (la app sigue funcionando, solo que sin el
/// "always-on").
final class WorkoutKeepAliveManager: NSObject, ObservableObject {
    static let shared = WorkoutKeepAliveManager()

    private let healthStore = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?

    /// true mientras la sesión de mantener-despierto está activa.
    @Published var activa = false

    private override init() { super.init() }

    /// Pide el permiso mínimo de HealthKit una sola vez. Golf no lee datos
    /// sensibles, pero HKWorkoutSession exige autorización para poder crear
    /// la sesión. Se puede llamar en cada aparición de la vista; si ya está
    /// concedido, HealthKit no vuelve a molestar al usuario.
    func solicitarPermiso() {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let tipos: Set = [HKObjectType.workoutType()]
        healthStore.requestAuthorization(toShare: tipos, read: tipos) { _, _ in }
    }

    /// Arranca la sesión de golf. Idempotente: si ya hay una activa, no hace
    /// nada (no crea sesiones duplicadas).
    func iniciar() {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        guard session == nil else { return }

        let config = HKWorkoutConfiguration()
        config.activityType = .golf
        config.locationType = .outdoor

        do {
            let s = try HKWorkoutSession(healthStore: healthStore, configuration: config)
            let b = s.associatedWorkoutBuilder()
            b.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore,
                                                   workoutConfiguration: config)
            s.delegate = self
            b.delegate = self

            session = s
            builder = b

            let inicio = Date()
            s.startActivity(with: inicio)
            b.beginCollection(withStart: inicio) { _, _ in }

            DispatchQueue.main.async { self.activa = true }
        } catch {
            // Si falla (permiso denegado, config incompleta), la app sigue
            // andando sin el "always-on". No bloqueamos nada.
            session = nil
            builder = nil
            DispatchQueue.main.async { self.activa = false }
        }
    }

    /// Cierra la sesión al terminar la ronda (o al salir del GPS en el iPhone).
    func detener() {
        guard let s = session else { return }
        s.end()
        builder?.endCollection(withEnd: Date()) { [weak self] _, _ in
            self?.builder?.finishWorkout { _, _ in }
            self?.builder = nil
        }
        session = nil
        DispatchQueue.main.async { self.activa = false }
    }
}

extension WorkoutKeepAliveManager: HKWorkoutSessionDelegate {
    func workoutSession(_ workoutSession: HKWorkoutSession,
                        didChangeTo toState: HKWorkoutSessionState,
                        from fromState: HKWorkoutSessionState,
                        date: Date) {
        if toState == .ended || toState == .stopped {
            DispatchQueue.main.async { self.activa = false }
        }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession,
                        didFailWithError error: Error) {
        DispatchQueue.main.async { self.activa = false }
    }
}

extension WorkoutKeepAliveManager: HKLiveWorkoutBuilderDelegate {
    // No usamos las métricas (ritmo cardiaco, calorías, etc.) — solo nos
    // interesa que la sesión mantenga la app viva. Pero el protocolo exige
    // implementar estos dos métodos.
    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder,
                        didCollectDataOf collectedTypes: Set<HKSampleType>) {}
    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
}
