# Apple Watch — distancia al hoyo + anotar golpes (guía de instalación)

Esto agrega un companion app de Apple Watch que muestra el hoyo actual, la
distancia al green y tus golpes, y te deja sumar/restar/guardar sin sacar el
teléfono del bolsillo. El reloj NO llama al backend ni tiene login propio:
todo pasa por el iPhone (que ya tiene la sesión abierta), vía
WatchConnectivity — el mismo patrón que ya usa la Live Activity, solo que
esta vez hacia el reloj y no hacia el Dynamic Island.

El código Dart/Swift del lado iPhone ya está listo:
- `lib/watch_connectivity_service.dart` (Dart, conectado en `lib/gps_screen.dart`)
- `ios/Runner/WatchSessionManager.swift` (puente nativo, ya conectado en `AppDelegate.swift`)

Lo que falta son los pasos que **solo se pueden hacer a mano en Xcode**
(crear el target del Watch App) — no hay forma de generarlos por código.
Tómate ~15-20 minutos, una sola vez.

Requisitos: Apple Watch emparejado con tu iPhone 16, con watchOS razonablemente
reciente (9 o más nuevo).

---

## 1. Crear el target de Watch App

1. Abre `ios/Runner.xcworkspace` en Xcode (NO el `.xcodeproj`).
2. Menú **File → New → Target...**
3. En la pestaña **watchOS**, elige **Watch App** → **Next**.
4. Nombre del producto: `TeeClubWatch`.
5. Interface: **SwiftUI**. Life Cycle: **SwiftUI App**. Language: **Swift**.
6. En "Embed in Companion Application" elige **Runner** (así queda ligado al
   iPhone app, no como app standalone independiente).
7. **Finish** → cuando aparezca la alerta para activar el nuevo scheme, click
   **Activate**.

Esto crea una carpeta nueva `TeeClubWatch/` con unos archivos de ejemplo
(`TeeClubWatchApp.swift`, `ContentView.swift`, y a veces un
`Assets.xcassets`). Vamos a reemplazar el contenido de los `.swift`, no hace
falta tocar los assets.

## 2. Reemplazar el código Swift

Ya te dejé listos 3 archivos en `ios/TeeClubWatch/` (fuera de la carpeta que
generó Xcode, como referencia). Copia el CONTENIDO de cada uno al archivo
correspondiente que Xcode creó dentro de `TeeClubWatch Watch App/` (o como
se llame la carpeta que generó — el nombre exacto varía un poco según la
versión de Xcode):

- `TeeClubWatchApp.swift` → reemplaza el `@main struct ... App` que generó Xcode.
- `ContentView.swift` → reemplaza la vista de ejemplo ("Hello, world").
- `WatchConnectivityManager.swift` → es un archivo NUEVO, agrégalo a la
  carpeta del target (clic derecho sobre la carpeta → **Add Files to
  "Runner"...** → selecciónalo → asegúrate de tildar el target `TeeClubWatch
  Watch App`, NO `Runner`).

⚠️ No hace falta App Group ni ninguna capability especial para
WatchConnectivity — a diferencia de la Live Activity, funciona solo con que
ambos targets (Runner y TeeClubWatch) estén firmados con el mismo Team ID
(ya lo están, Xcode lo hace automático).

## 3. Bundle Identifier del Watch App

Xcode debería haberlo puesto automático como
`<tu-bundle-id-de-Runner>.watchkitapp` al elegir "Embed in Companion
Application" en el paso 1. Confírmalo en:

- Target `TeeClubWatch Watch App` → pestaña **General** → **Bundle Identifier**.

Si por algún motivo quedó suelto (sin el sufijo `.watchkitapp` colgando del
bundle id de Runner), corrígelo a mano — si no coincide el prefijo, el
sistema no lo reconoce como companion app del mismo iPhone app.

## 4. Compilar y correr

En terminal, desde la carpeta del proyecto Flutter (por si acaso, aunque
esto no toca nada de Flutter/Dart):

```bash
flutter pub get
cd ios && pod install && cd ..
```

Luego, en Xcode:

1. Selecciona el scheme **Runner** (no el de TeeClubWatch) y como destino tu
   iPhone.
2. Compila (▶) y déjalo correr en el iPhone.
3. Ahora selecciona el scheme **TeeClubWatch Watch App** y como destino tu
   Apple Watch (debería aparecer en la lista si está emparejado y
   desbloqueado).
4. Compila (▶) — la primera vez puede tardar un poco más y pedirte confiar
   en el desarrollador en el reloj (Ajustes → General → VPN y Gestión de
   Dispositivos, en el Watch o en el iPhone según el modelo).

## 5. Cómo probarlo

1. Abre TeeClub en el iPhone, entra a una ronda y abre la pantalla de GPS de
   un hoyo.
2. En el reloj, abre TeeClubWatch — debería mostrar el hoyo, la distancia y
   tus golpes en unos segundos.
3. Toca +/- en el reloj — el número debería cambiar ahí y también reflejarse
   en la cajita de anotación del iPhone (son el mismo estado).
4. Toca "Guardar y siguiente hoyo" en el reloj — debería guardar el golpe
   (igual que si tocaras la flecha verde en el iPhone) y avanzar de hoyo en
   ambos dispositivos.
5. Sal del GPS en el iPhone (volver a la tarjeta) — el reloj debería volver
   a mostrar "Esperando ronda…".

## Si no aparece nada / no actualiza

- Confirma que el Apple Watch esté desbloqueado y cerca del iPhone (WatchConnectivity
  necesita Bluetooth/WiFi activos en ambos).
- Revisa que el Bundle Identifier del target Watch termine en `.watchkitapp`
  colgando del de Runner (paso 3).
- Si tocas +/- en el reloj y no pasa nada en el iPhone: revisa la consola de
  Xcode con el iPhone conectado por cable — busca líneas de
  `WatchSessionManager` o errores de `WCSession`.
- Si el iPhone actualiza pero el reloj no: puede ser que el reloj no esté
  "reachable" en ese momento (app de Watch cerrada) — `updateApplicationContext`
  igual debería reflejarse la próxima vez que abras la app del reloj, aunque
  con un poco de demora.
- Si nada de esto funciona, dime y reviso el log de Xcode con el cable
  conectado.

## Qué NO incluye esta primera versión (a propósito, para no complicar el MVP)

- El reloj no funciona sin el iPhone cerca (no hay llamadas de red propias
  desde el Watch). Si más adelante quieres que funcione standalone (solo con
  el reloj, celular guardado), eso es una fase 2 — requeriría manejar
  auth/sesión en el reloj directamente.
- No hay anotación de golpes de TUS COMPAÑEROS desde el reloj, solo los
  propios (igual que la cajita rápida del iPhone — para anotar a todo el
  grupo sigue habiendo que usar la tarjeta completa en el teléfono).
