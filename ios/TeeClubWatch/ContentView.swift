import SwiftUI

struct ContentView: View {
    @ObservedObject var conectividad = WatchConnectivityManager.shared
    // ✨ Mantiene el reloj despierto durante la ronda (HKWorkoutSession).
    @ObservedObject var keepAlive = WorkoutKeepAliveManager.shared

    var body: some View {
        contenido
            // Pide permiso de HealthKit la primera vez (no molesta si ya está dado).
            .onAppear { WorkoutKeepAliveManager.shared.solicitarPermiso() }
            // Arranca la sesión cuando empieza la ronda y la cierra al terminar,
            // así la app no se suspende mientras el jugador está en la cancha.
            .onChange(of: conectividad.rondaActiva) { activa in
                if activa {
                    WorkoutKeepAliveManager.shared.iniciar()
                } else {
                    WorkoutKeepAliveManager.shared.detener()
                }
            }
    }

    @ViewBuilder
    private var contenido: some View {
        if !conectividad.rondaActiva {
            VStack(spacing: 8) {
                Image(systemName: "figure.golf")
                    .font(.system(size: 32))
                Text("Esperando ronda…")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)
                Text("Abre el GPS en el iPhone")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .padding()
        } else {
            VStack(spacing: 6) {
                // Navegación de hoyos: ‹ retrocede, › avanza (sin anotar —
                // solo para mirar/moverse entre hoyos, igual que las flechas
                // manuales del GPS en el iPhone).
                HStack(spacing: 6) {
                    Button(action: { conectividad.enviarAccion("hoyo_anterior") }) {
                        Image(systemName: "chevron.left.circle.fill")
                            .font(.system(size: 20))
                    }
                    .buttonStyle(.plain)

                    VStack(spacing: 0) {
                        Text("Hoyo \(conectividad.hoyo)")
                            .font(.headline)
                        Text("Par \(conectividad.par)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)

                    Button(action: { conectividad.enviarAccion("hoyo_siguiente") }) {
                        Image(systemName: "chevron.right.circle.fill")
                            .font(.system(size: 20))
                    }
                    .buttonStyle(.plain)
                }

                Text("\(conectividad.distancia) yd")
                    .font(.system(size: 38, weight: .bold))
                Text("al green")
                    .font(.caption2)
                    .foregroundColor(.secondary)

                Divider()

                HStack(spacing: 14) {
                    Button(action: { conectividad.enviarAccion("restar") }) {
                        Image(systemName: "minus.circle.fill")
                            .font(.system(size: 26))
                    }
                    .buttonStyle(.plain)
                    .disabled(conectividad.misGolpes <= 1)

                    Text("\(conectividad.misGolpes)")
                        .font(.system(size: 26, weight: .bold))
                        .frame(minWidth: 36)

                    Button(action: { conectividad.enviarAccion("sumar") }) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 26))
                    }
                    .buttonStyle(.plain)
                    .disabled(conectividad.misGolpes >= 15)
                }

                Button(action: { conectividad.enviarAccion("guardar") }) {
                    Text("Guardar y siguiente hoyo")
                        .font(.caption2)
                        .multilineTextAlignment(.center)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)

                Text("Total: \(conectividad.total) (\(textoVsPar(conectividad.vsPar)))")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 4)
        }
    }

    private func textoVsPar(_ v: Int) -> String {
        if v == 0 { return "E" }
        return v > 0 ? "+\(v)" : "\(v)"
    }
}

#Preview {
    ContentView()
}
