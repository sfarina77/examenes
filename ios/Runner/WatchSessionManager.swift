import Foundation
import Flutter
import WatchConnectivity

/// ✨ INYECTADO: puente entre el companion app de Apple Watch y Flutter, vía
/// WatchConnectivity (WCSession). Ver lib/watch_connectivity_service.dart
/// del lado Dart — ahí está el contexto completo de por qué el Watch no
/// llama al backend directo (todo pasa por acá y por el teléfono, que ya
/// tiene la sesión/auth y la lógica de guardado de golpes).
///
/// Canal: "com.salvatore.paragonapp/watch"
///   Dart -> Swift -> Watch:
///     - "actualizarEstado" { hoyo, par, distancia, total, vsPar, misGolpes }
///     - "terminarRonda"
///   Watch -> Swift -> Dart:
///     - invokeMethod("watchAccion", { "accion": "sumar"|"restar"|"guardar" })
///
/// Ver WATCH_APP_SETUP.md en la raíz del proyecto para el paso a paso de
/// Xcode (crear el target de Watch App, etc.) — este archivo solo cubre el
/// lado iPhone, que no requiere ningún target nuevo (ya vive en Runner).
class WatchSessionManager: NSObject, WCSessionDelegate {
    static let shared = WatchSessionManager()

    private var channel: FlutterMethodChannel?
    private var session: WCSession?

    private override init() { super.init() }

    /// Se llama una sola vez desde AppDelegate, ya con el FlutterViewController
    /// creado (hace falta su binaryMessenger para registrar el canal).
    func configure(with controller: FlutterViewController) {
        channel = FlutterMethodChannel(
            name: "com.salvatore.paragonapp/watch",
            binaryMessenger: controller.binaryMessenger
        )
        channel?.setMethodCallHandler { [weak self] call, result in
            self?.manejarLlamadaDeFlutter(call, result: result)
        }

        guard WCSession.isSupported() else { return }
        session = WCSession.default
        session?.delegate = self
        session?.activate()
    }

    private func manejarLlamadaDeFlutter(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let session = session, session.activationState == .activated else {
            result(nil)
            return
        }
        switch call.method {
        case "actualizarEstado":
            guard let args = call.arguments as? [String: Any] else { result(nil); return }
            // Si el Watch está alcanzable ahora (app abierta en el reloj),
            // sendMessage llega casi al instante. updateApplicationContext se
            // manda SIEMPRE también, como respaldo — deja el último estado
            // guardado por si el Watch no estaba alcanzable en este momento.
            if session.isReachable {
                session.sendMessage(args, replyHandler: nil, errorHandler: nil)
            }
            try? session.updateApplicationContext(args)
            result(nil)
        case "terminarRonda":
            let payload: [String: Any] = ["terminada": true]
            if session.isReachable {
                session.sendMessage(payload, replyHandler: nil, errorHandler: nil)
            }
            try? session.updateApplicationContext(payload)
            result(nil)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    // MARK: - WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        // No hace falta hacer nada especial acá — si falla, simplemente no
        // se manda/recibe nada, igual que si no hubiera Watch emparejado.
    }

    // Requeridos por el protocolo en iOS (no aplican a watchOS), aunque esta
    // app no soporte múltiples Watch emparejados a la vez.
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }

    // Mensaje del Watch sin respuesta esperada.
    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        reenviarAccionAFlutter(message)
    }

    // Mensaje del Watch CON respuesta esperada (WatchApp usa sendMessage con
    // replyHandler para saber que llegó) — contestamos vacío, no hace falta
    // devolver nada real.
    func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        reenviarAccionAFlutter(message)
        replyHandler([:])
    }

    private func reenviarAccionAFlutter(_ message: [String: Any]) {
        guard let accion = message["accion"] as? String else { return }
        DispatchQueue.main.async {
            self.channel?.invokeMethod("watchAccion", arguments: ["accion": accion])
        }
    }
}
