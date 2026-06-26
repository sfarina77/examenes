import ActivityKit
import WidgetKit
import SwiftUI

// ⚠️ Este nombre tiene que ser EXACTAMENTE "LiveActivitiesAppAttributes",
// si lo cambias la Live Activity se crea pero nunca aparece en pantalla.
struct LiveActivitiesAppAttributes: ActivityAttributes, Identifiable {
    public typealias LiveDeliveryData = ContentState
    public struct ContentState: Codable, Hashable {}
    var id = UUID()
}

extension LiveActivitiesAppAttributes {
    func prefixedKey(_ key: String) -> String {
        return "\(id)_\(key)"
    }
}

// Mismo App Group ID configurado en el paso 2 y en
// lib/live_activity_service.dart (_kAppGroupId). Si cambias uno, cambia el otro.
let sharedDefault = UserDefaults(suiteName: "group.com.salvatore.paragonapp")!

func textoVsPar(_ v: Int) -> String {
    if v == 0 { return "E" }
    return v > 0 ? "+\(v)" : "\(v)"
}

func colorVsPar(_ v: Int) -> Color {
    if v > 0 { return .red }
    if v < 0 { return .green }
    return .white
}

struct TeeClubLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LiveActivitiesAppAttributes.self) { context in
            // ✨ INYECTADO: "tipo" distingue la franja de RONDA EN JUEGO
            // (hoyo/distancia/total) de la de COUNTDOWN al tee time. Ambas
            // usan el mismo struct/Activity, solo cambian qué datos guardan
            // en UserDefaults según cuál arrancó Flutter.
            let tipo = sharedDefault.string(forKey: context.attributes.prefixedKey("tipo")) ?? "ronda"

            if tipo == "tee_time" {
                let epoch = sharedDefault.double(forKey: context.attributes.prefixedKey("teeTimeEpoch"))
                let horario = sharedDefault.string(forKey: context.attributes.prefixedKey("horario")) ?? ""
                let fechaSalida = Date(timeIntervalSince1970: epoch)

                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("⛳ Tu tee time").font(.caption).foregroundColor(.white.opacity(0.7))
                        Text(horario).font(.caption2).foregroundColor(.white.opacity(0.5))
                    }
                    Spacer()
                    // Text(timerInterval:) cuenta hacia atrás SOLO, sin que la
                    // app tenga que mandar updates cada segundo.
                    Text(timerInterval: Date.now...fechaSalida, countsDown: true)
                        .font(.title2).bold().foregroundColor(.white)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 80)
                }
                .padding()
                .activityBackgroundTint(Color.black.opacity(0.85))
                .activitySystemActionForegroundColor(Color.white)
            } else {
                let hoyo = sharedDefault.integer(forKey: context.attributes.prefixedKey("hoyo"))
                let par = sharedDefault.integer(forKey: context.attributes.prefixedKey("par"))
                let distancia = sharedDefault.integer(forKey: context.attributes.prefixedKey("distancia"))
                let total = sharedDefault.integer(forKey: context.attributes.prefixedKey("total"))
                let vsPar = sharedDefault.integer(forKey: context.attributes.prefixedKey("vsPar"))

                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("⛳ Hoyo \(hoyo)").font(.caption).foregroundColor(.white.opacity(0.7))
                        Text("Par \(par)").font(.caption2).foregroundColor(.white.opacity(0.5))
                    }
                    Spacer()
                    VStack(spacing: 2) {
                        Text("\(distancia) yd").font(.title2).bold().foregroundColor(.white)
                        Text("al green").font(.caption2).foregroundColor(.white.opacity(0.5))
                    }
                    Spacer()
                    VStack(spacing: 2) {
                        Text("\(total)").font(.title2).bold().foregroundColor(.white)
                        Text(textoVsPar(vsPar)).font(.caption2).foregroundColor(colorVsPar(vsPar))
                    }
                }
                .padding()
                .activityBackgroundTint(Color.black.opacity(0.85))
                .activitySystemActionForegroundColor(Color.white)
            }

        } dynamicIsland: { context in
            let tipo = sharedDefault.string(forKey: context.attributes.prefixedKey("tipo")) ?? "ronda"

            if tipo == "tee_time" {
                let epoch = sharedDefault.double(forKey: context.attributes.prefixedKey("teeTimeEpoch"))
                let fechaSalida = Date(timeIntervalSince1970: epoch)

                return DynamicIsland {
                    DynamicIslandExpandedRegion(.leading) {
                        Text("⛳ Tee time").font(.caption)
                    }
                    DynamicIslandExpandedRegion(.trailing) {
                        Text(timerInterval: Date.now...fechaSalida, countsDown: true).font(.headline)
                    }
                } compactLeading: {
                    Text("⛳").font(.caption2)
                } compactTrailing: {
                    Text(timerInterval: Date.now...fechaSalida, countsDown: true).font(.caption2).frame(width: 40)
                } minimal: {
                    Text("⛳").font(.caption2)
                }
            }

            let hoyo = sharedDefault.integer(forKey: context.attributes.prefixedKey("hoyo"))
            let distancia = sharedDefault.integer(forKey: context.attributes.prefixedKey("distancia"))
            let total = sharedDefault.integer(forKey: context.attributes.prefixedKey("total"))
            let vsPar = sharedDefault.integer(forKey: context.attributes.prefixedKey("vsPar"))

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text("⛳ Hoyo \(hoyo)").font(.caption)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("\(distancia) yd").font(.headline)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("Total \(total) (\(textoVsPar(vsPar)))").font(.caption)
                }
            } compactLeading: {
                Text("⛳\(hoyo)").font(.caption2)
            } compactTrailing: {
                Text("\(distancia)yd").font(.caption2)
            } minimal: {
                Text("⛳").font(.caption2)
            }
        }
    }
}
