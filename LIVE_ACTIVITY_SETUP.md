# Live Activity (Dynamic Island / pantalla de bloqueo) — guía de instalación

Esto agrega la franja que se ve en el Dynamic Island (o en la pantalla de
bloqueo) con el hoyo actual, la distancia al green y tu total de golpes,
mientras usas otra app o tienes el teléfono bloqueado.

El código Dart/Flutter ya está listo (`lib/live_activity_service.dart`,
conectado en `lib/gps_screen.dart`). Lo que falta son unos pasos que **solo
se pueden hacer a mano en Xcode** — no hay forma de generarlos por código.
Tómate ~15 minutos para esto, una sola vez.

Requisitos: iPhone con iOS 16.1+ (tu iPhone 16 cumple de sobra).

---

## 1. Crear la Widget Extension

1. Abre `ios/Runner.xcworkspace` en Xcode (NO el `.xcodeproj`).
2. Menú **File → New → Target...**
3. Elige **Widget Extension** → **Next**.
4. Nombre del producto: `TeeClubLiveActivity`.
5. En "Embed in Application" elige **Runner**.
6. Si Xcode te muestra un checkbox **"Include Live Activity"**, márcalo (te
   genera un esqueleto que vamos a reemplazar igual).
7. **Finish** → cuando aparezca la alerta para activar el nuevo scheme, click
   **Activate**.

Esto crea una carpeta nueva `TeeClubLiveActivity/` con un archivo
`TeeClubLiveActivity.swift` (o similar). Más abajo en el paso 4 reemplazas
TODO el contenido de ese archivo.

## 2. Capacidades (Signing & Capabilities)

Con el proyecto seleccionado en el panel izquierdo:

**En el target `Runner`:**
- `+ Capability` → **Push Notifications** (solo aquí, no en la extensión).
- `+ Capability` → **App Groups** → `+` para crear uno nuevo:
  `group.com.salvatore.paragonapp` → déjalo marcado (✓).

**En el target `TeeClubLiveActivity`:**
- `+ Capability` → **App Groups** → marca el MISMO grupo
  `group.com.salvatore.paragonapp` (debe aparecer en la lista, solo hay que
  tildarlo).

⚠️ Si el identificador de grupo no coincide exactamente entre los dos
targets y `lib/live_activity_service.dart` (`_kAppGroupId`), la Live
Activity se crea pero se ve vacía.

## 3. Info.plist — habilitar Live Activities

Agrega esta clave en el `Info.plist` de **AMBOS** targets (`Runner` Y
`TeeClubLiveActivity`):

```xml
<key>NSSupportsLiveActivities</key>
<true/>
```

✅ Ya agregué esta clave en `ios/Runner/Info.plist` (el de `Runner`). Falta
agregarla en el Info.plist de la extensión nueva — ese lo crea Xcode junto
con el target, en su propia carpeta.

## 4. Reemplazar el código Swift de la extensión

Abre el archivo `TeeClubLiveActivity.swift` que creó Xcode (dentro de la
carpeta `TeeClubLiveActivity/`) y **reemplaza todo su contenido** por esto:

```swift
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
```

> Nota: este código es un punto de partida funcional, no un diseño final.
> Una vez que veas la Live Activity en tu iPhone, podemos ajustar colores,
> tamaños y qué tanto texto cabe — eso lo iteramos fácil después.

## 7. Countdown de "tee time en 60 minutos" — piezas adicionales

Esto es nuevo: además de la franja de la ronda en juego, ahora hay una
segunda Live Activity que avisa "tu tee time es en 60 minutos" con un
reloj que cuenta hacia atrás solo, y manda una notificación push a cada
jugador del horario. El código Dart/Swift ya está listo (ver el paso 4
arriba, ya actualizado con la rama `tipo == "tee_time"`). Falta:

### 7.1 Habilitar "Background Modes" en Xcode (para recibir el push en background)

En el target **Runner** → pestaña **Signing & Capabilities**:
- `+ Capability` → **Background Modes** → marca **Remote notifications**.

Sin esto, el countdown solo arranca cuando la app está ABIERTA en el
momento exacto en que llega el push (sigue mostrando la notificación
igual, solo que la Live Activity no se crea sola en background).

### 7.2 Crear el Cloud Scheduler que dispara los avisos

Este es el job que cada cierto tiempo le pega a `/cron/tee-time-reminders`
para que revise si hay algún tee time saliendo en ~60 minutos. Se corre
UNA vez para crearlo (desde tu Mac, con `gcloud` ya configurado):

```bash
gcloud scheduler jobs create http tee-time-reminders \
  --location=us-central1 \
  --schedule="*/15 * * * *" \
  --uri="https://paragon-api-dev-626760352198.us-central1.run.app/cron/tee-time-reminders" \
  --http-method=GET
```

Esto lo corre cada 15 minutos — el endpoint busca una ventana de 50 a 70
minutos antes de cada tee time, así que ninguno se queda sin avisar aunque
el scheduler se atrase un poco. Si quieres probarlo ahora mismo sin
esperar al cron, puedes pegarle directo desde el navegador o `curl`:

```bash
curl "https://paragon-api-dev-626760352198.us-central1.run.app/cron/tee-time-reminders"
```

(Solo va a avisar si hay algún tee time real reservado entre 50 y 70
minutos a partir de ahora — si no hay ninguno, responde
`horarios_procesados: 0` y no es un error.)

## 5. Instalar dependencias y compilar

En terminal, desde la carpeta del proyecto Flutter:

```bash
flutter pub get
cd ios && pod install && cd ..
```

Luego abre de nuevo `ios/Runner.xcworkspace` en Xcode, selecciona tu iPhone
como destino, y compila (▶) directo desde ahí (no desde VS Code) la primera
vez, para que tome bien el nuevo target. Después ya puedes seguir
trabajando desde VS Code como siempre.

## 6. Cómo probarlo

1. Abre TeeClub, entra a una ronda y abre la pantalla de GPS de un hoyo.
2. Sal de la app (botón Home o deslizar hacia arriba) — la franja debería
   aparecer en el Dynamic Island.
3. Bloquea el teléfono — debería verse también en la pantalla de bloqueo.
4. Anota golpes o cambia de hoyo desde la app — la próxima vez que mires el
   Dynamic Island debería estar actualizado (puede demorar unos segundos,
   hay un límite de actualizaciones para no gastar batería).
5. Vuelve a la tarjeta (sal del GPS) — la franja debería desaparecer.

## Si no aparece nada

- Revisa que el App Group sea idéntico en `Runner`, en
  `TeeClubLiveActivity` y en `_kAppGroupId` del archivo Dart.
- Revisa que `NSSupportsLiveActivities` esté en el Info.plist de los DOS
  targets.
- El struct debe llamarse exactamente `LiveActivitiesAppAttributes`.
- Confirma que el iPhone tenga iOS 16.1 o más nuevo.
- Si nada de esto funciona, dime y reviso el log de Xcode con el cable
  conectado.
