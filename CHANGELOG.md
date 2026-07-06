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
