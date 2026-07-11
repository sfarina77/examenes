# CHANGELOG — App Flutter (paragon-app / TeeClub)

Un renglón por cada build que se compila y sube (TestFlight o Play Store),
para poder ubicar rápido en qué versión empezó un error. La versión de acá es
la de `pubspec.yaml` (`version: X.Y.Z+build`), y coincide con el tag de git.

Antes de cada build para subir:
1. Subí `version:` en `pubspec.yaml` (el número de build, después del `+`,
   siempre tiene que subir — Apple/Google no aceptan repetir uno ya usado).
2. Agregá un renglón acá arriba de todo (más reciente primero).
3. Commiteá y tagueá con el mismo número (`git tag vX.Y.Z-buildN`), push.
4. Recién ahí Archive → Distribute en Xcode (o el build de Android).

---

## [1.0.1+15] - Raquetas, Restaurantes/Pedidos, y fixes

- **Raqueta**: nueva reserva de canchas desde la app (agenda por cancha,
  reservar 1/2 bloques con acompañantes, "Mis Reservas" con cancelar) —
  `canchas_screen.dart`, conectado al backend de canchas.
- **Restaurantes**: menús reales del backend + pedidos (delivery a residencia
  o recoger). Carrito, notas por plato ("sin queso"…), y **PIN de
  confirmación** que llega por notificación push. "Mis pedidos" con estado y
  cancelar (solo pendiente/confirmado <5 min). Pantalla de **cocina/staff**
  para admins (avanzar estados). `restaurantes_screen.dart`.
- **Directorio**: fix del marcador cuando un contacto tiene dos números
  (antes los pegaba; ahora muestra un selector).
- Menú "Raqueta" y "Restaurantes" reconectados; se quitaron los menús
  hardcodeados.

## [1.0.1+14] - Apple Watch: mantener despierto + navegar hoyos

- Companion Apple Watch: nueva `HKWorkoutSession` de golf
  (`WorkoutKeepAliveManager.swift`) que mantiene la app del reloj despierta y
  con pantalla activa durante la ronda, para que no se suspenda al bajar la
  muñeca y no se pierda la sincronización con el iPhone. Requiere capability
  HealthKit + Background Mode "Workout processing" (ver `WATCH_KEEPALIVE_SETUP.md`).
- Reloj: botones ‹ › para navegar entre hoyos (adelante/atrás) sin anotar,
  reusando `_cambiarHoyo` del GPS (acciones `hoyo_anterior`/`hoyo_siguiente`).
- Fix de proyecto: `Info.plist` del target Watch movido dentro de su carpeta
  con excepción de membresía (mismo patrón que la Live Activity) para que
  compile.

## [1.0.1+13] - Cierre de partido "Finalizado" + recordatorios de firma

- Tarjeta (`ScorecardScreen` en `main.dart`): banner **"Partido finalizado"**
  cuando la ronda se cerró o firmaron todos (usa `closed_at`/`finalizado` del
  backend, ya no depende de llegar al hoyo 18 — cubre 9 hoyos y match play).
- Tarjeta: botón **"Recordar"** junto a cada jugador que no firmó — manda un
  push de recordatorio (`POST /scores/recordar-firma`). Lo puede usar
  cualquiera del grupo.
- Leaderboards (`live_leaderboard.dart`, `leaderboard_empresas.dart`): ahora
  muestran **"Finalizado"** usando el flag `finalizado` del backend en lugar
  de exigir 18 hoyos jugados.

---

## [1.0.1+12] - Cumplimiento App Store + Directorio de contactos

- Cumplimiento App Store: se eliminó por completo el código de apuestas
  (Match Play / Nassau / Skins / Apuestas Grupales) de `gps_screen.dart`
  (~407 líneas) — la app ya no tiene ningún contenido de juego simulado,
  para resolver el rechazo de la guía de gambling. Rating actualizado a 4+
  en App Store Connect.
- Fix: `catchError` en `tv_kiosk720.dart` (ya no traga errores en silencio)
  y uso de `BuildContext` tras `await` en `gps_screen.dart` (guardado con
  `mounted`).
- Migradas APIs deprecadas: `desiredAccuracy` → `LocationSettings`,
  `BitmapDescriptor.fromBytes` → `.bytes`, `RadioListTile` → `RadioGroup`.
  Los `print()` pasaron a `debugPrint()`.
- Agregado: **Directorio de contactos del club** — nueva pantalla
  (`directorio_screen.dart`) accesible desde el home ("Contactos"), que
  lista nombres, cargos, email y teléfono de las áreas/personas clave del
  club, con botones para llamar y enviar correo. Datos desde
  `GET /club/contactos` (backend api v1.2.0).

---

## [1.0.1+8] - Fix reconexión Apple Watch + versión visible + limpieza leaderboard

- Fix: Apple Watch — se agregó manejo de `sessionDidBecomeInactive` /
  `sessionDidDeactivate` (reactivando la sesión de WatchConnectivity) para
  que el companion se reconecte solo si el enlace se cae, en vez de quedar
  sin datos hasta reabrir la app.
- Agregado: versión/build visibles al final de "Mi Perfil"
  (`TeeClub vX.Y.Z (build N)`), leídos del propio build instalado con
  `package_info_plus`. Sirve para confirmar en el momento qué build tiene
  instalado un iPhone, sin conectar el cable.
- Limpieza del leaderboard en vivo (simplifica la tarjeta de cada jugador:
  foto, nombre + hoyo, total gross).
- Ajustes en pantalla de GPS, tarjetas de historial y confirmación de
  planillas (envío de PDF).
- Fix (proyecto Xcode, sin cambio de código Dart/Swift): el target
  "TeeClubWatch Watch App" no subía a App Store Connect. Tres problemas
  encadenados, todos en `project.pbxproj`:
  1. Faltaba `INFOPLIST_KEY_WKApplication = YES` (requerido para Watch App
     standalone) — causaba el error 90906 al subir.
  2. El app icon del Watch (`AppIcon.appiconset`) estaba vacío — causaba
     error 90391 "Missing Icons". Se agregó el ícono (reusando el de 1024x1024
     de iOS) y se referenció en `Contents.json`.
  3. `WATCHOS_DEPLOYMENT_TARGET` estaba en 8.7 (watchOS 8), incompatible con
     el formato de ícono único "universal" (requiere watchOS 9+) — causaba
     error 91164 "Invalid MinimumOSVersion". Se subió a 10.0.
  4. El target Watch heredaba `SUPPORTED_PLATFORMS = iphoneos` del proyecto
     (seteo pensado para el target Runner) en las configuraciones Release y
     Profile, aunque su `SDKROOT` sí era `watchos` — esto hacía que el
     compilador de asset catalog ignorara el ícono watchOS por "plataforma
     incorrecta" incluso después de agregarlo. Se agregó
     `SUPPORTED_PLATFORMS = watchos` explícito en el target Watch (Debug/
     Release/Profile) para que no dependa del valor del proyecto.
  Con estos 4 fixes, build 1.0.1 (8) subió correctamente a App Store Connect
  (app "TeeClub - El Encanto", bundle `com.elencanto.teeclub`) el 2026-07-06.
  Es también el fix más probable del bug pendiente donde el companion de
  Watch no aparecía al instalar vía TestFlight (solo funcionaba por cable).

---

## [1.0.1+7] - Apple Watch companion

- Apple Watch: companion que muestra hoyo/par/distancia/total y permite
  sumar/restar/guardar golpes sin sacar el celular (reusa los datos de la
  Live Activity). El Watch no llama al backend directo — todo pasa por
  WatchConnectivity hacia el iPhone.
- Fix: huella dactilar en Android (FlutterFragmentActivity).

## Antes de este archivo

No se llevó un registro build-por-build de las versiones previas. Los hitos
grandes que sí quedaron documentados están en `ESTADO_DEL_PROYECTO.md` (en
la carpeta TeeClub) y en el historial de `git log`.
