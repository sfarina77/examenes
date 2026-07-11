# Apple Watch — mantener la app despierta durante la ronda (guía Xcode)

Esto arregla el problema de que **la app del reloj se suspende** a los pocos
segundos de bajar la muñeca y deja de sincronizar con el iPhone. La solución
es una `HKWorkoutSession` de golf: mientras la ronda está activa, el sistema
mantiene la app en primer plano, con la pantalla "always-on", igual que la
app de Actividad/Workout.

El código ya está listo:
- `ios/TeeClubWatch Watch App/WorkoutKeepAliveManager.swift` (archivo NUEVO)
- `ios/TeeClubWatch Watch App/ContentView.swift` (ya modificado: arranca/para
  la sesión según la ronda)

Faltan 3 pasos manuales en Xcode (una sola vez, ~5 min). Sin ellos, la app
compila pero el "always-on" no funciona (el manager falla en silencio).

---

## 1. Agregar el archivo nuevo al target del Watch

Igual que hiciste con `WatchConnectivityManager.swift`:

1. Abre `ios/Runner.xcworkspace` en Xcode (el `.xcworkspace`, no el `.xcodeproj`).
2. En el navegador de la izquierda, clic derecho sobre la carpeta del target
   **TeeClubWatch Watch App** → **Add Files to "Runner"…**
3. Selecciona `WorkoutKeepAliveManager.swift` (dentro de esa misma carpeta).
4. ⚠️ Abajo, en **Add to targets**, tilda SOLO **TeeClubWatch Watch App**
   (NO `Runner`).
5. **Add**.

## 2. Agregar la capability HealthKit al target del Watch

`HKWorkoutSession` requiere HealthKit.

1. Selecciona el proyecto **Runner** (arriba del navegador) → target
   **TeeClubWatch Watch App** → pestaña **Signing & Capabilities**.
2. Botón **+ Capability** (arriba a la izquierda de esa pestaña).
3. Busca y agrega **HealthKit**.
4. NO hace falta tildar "Clinical Health Records" ni nada extra — solo que
   aparezca HealthKit en la lista de capabilities.

Esto agrega el entitlement `com.apple.developer.healthkit` al target del
Watch (Xcode lo firma automático con tu Team, igual que WatchConnectivity).

## 3. Activar el Background Mode "Workout processing"

Para que la sesión siga viva con la muñeca abajo:

1. Mismo lugar: target **TeeClubWatch Watch App** → **Signing & Capabilities**.
2. **+ Capability** → agrega **Background Modes**.
3. En la lista de Background Modes que aparece, tilda **Workout processing**.

## 4. Strings de uso de HealthKit (obligatorio o la app crashea al pedir permiso)

Apple exige textos de "para qué usas HealthKit". Como el Watch App usa
Info.plist generado (build settings `INFOPLIST_KEY_*`), lo más simple:

1. Target **TeeClubWatch Watch App** → pestaña **Build Settings** → busca
   `INFOPLIST_KEY_NSHealth`.
2. Rellena estos dos (si no aparecen, agrégalos con el botón **+** →
   "Add User-Defined Setting", con el nombre exacto):
   - `INFOPLIST_KEY_NSHealthShareUsageDescription` =
     `TeeClub usa una sesión de entrenamiento para mantener la pantalla activa mientras juegas y no perder tus golpes.`
   - `INFOPLIST_KEY_NSHealthUpdateUsageDescription` =
     `TeeClub registra la ronda como actividad de golf para mantener el reloj despierto durante el juego.`

   > Si tu target tiene un `Info.plist` propio en vez de generado, agrega esas
   > dos claves ahí (`NSHealthShareUsageDescription` /
   > `NSHealthUpdateUsageDescription`) con esos mismos textos.

## 5. Compilar y probar

1. `flutter pub get && (cd ios && pod install)` desde la carpeta del proyecto
   (por si acaso; esto no toca Flutter).
2. Corre primero **Runner** en el iPhone, luego **TeeClubWatch Watch App** en
   el Apple Watch.
3. La PRIMERA vez que abras el reloj con una ronda activa, te pedirá permiso
   de HealthKit → **Permitir**.
4. Entra a una ronda y abre el GPS en el iPhone. En el reloj debe verse el
   hoyo/distancia.
5. **Baja la muñeca** y espera unos segundos; vuelve a levantarla. Antes se
   suspendía; ahora la app debe seguir mostrando la ronda al instante (verás
   el indicador verde de "app de entrenamiento activa" arriba en la esfera).
6. Sal del GPS en el iPhone (volver a la tarjeta) → la sesión se cierra sola
   y desaparece el indicador de entrenamiento.

## Si algo no funciona

- **Crash al abrir el reloj / al pedir permiso**: faltan los strings del
  paso 4.
- **La app compila pero se sigue suspendiendo**: falta la capability
  HealthKit (paso 2) o el Background Mode (paso 3), o negaste el permiso —
  revísalo en el iPhone: app **Watch** → Salud/Privacidad, o en Ajustes →
  Salud → Acceso de apps.
- **"Cannot find 'WorkoutKeepAliveManager' in scope"** al compilar: el
  archivo del paso 1 no quedó agregado al target correcto (repite el paso 1
  y confirma el tilde en **TeeClubWatch Watch App**).

## Nota

Esto NO convierte el reloj en standalone: sigue necesitando el iPhone cerca
(la sincronización es por WatchConnectivity). Solo evita que la app se
suspenda durante la ronda. El modo standalone (jugar con el teléfono guardado
lejos) sigue siendo una fase 2 aparte.
