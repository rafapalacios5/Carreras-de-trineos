# Reporte de Auditoría App Store & Google Play Compliance

**Proyecto:** Carreras de Trineos 3D (`mobile/`)  
**Herramienta oficial ejecutada:** [`mjmirza/app-store-compliance`](https://github.com/mjmirza/app-store-compliance) (`Rule pack v2.6.0`, 122 fuentes verificadas hasta `2026-12-23`)  
**Cobertura del escaneo:** `iOS = 1`, `Android = 1`, `Flutter = 1` (`Coverage: complete`)  
**Fecha:** 2026-12-23

---

## 1. Veredicto del Escáner Automatizado

| Verificación | Herramienta | Resultado | Resumen |
|---|---|---|---|
| **Guard iOS + Android + Flutter** | `app-store-compliance-guard.sh` | ✅ **`CLEAR.` (exit 0)** | `critical=0`, `high=0`, `medium=2` (recordatorios manuales de consola) |
| **Apple Privacy Manifest** | `validate-privacy-manifest.py` | ✅ **PASS (exit 0)** | `PrivacyInfo.xcprivacy` válido (`NSPrivacyTracking=false`, `C617.1`, `CA92.1`) |
| **Metadata Apple App Store** | `metadata-audit.py` | ✅ **Clean (exit 0)** | `critical=0`, `high=0`, `medium=0`, `low=0` |
| **Metadata Google Play** | `metadata-audit.py --platform google` | ✅ **Clean (exit 0)** | `critical=0`, `high=0`, `medium=0`, `low=0` |
| **Accesibilidad iOS/Android** | `accessibility-audit.py` | ✅ **Clean (exit 0)** | `critical=0`, `high=0`, `medium=0`, `low=0` |

---

## 2. Hallazgos Resueltos en el Código y Manifiestos

| ID / Regla | Plataforma | Severidad Inicial | Corrección Aplicada | Archivo |
|---|---|---|---|---|
| `FLUTTER-NO-IOS-RUNNER-FOUND` | iOS / Android | Medium / Not Checked | Se agregaron los manifiestos nativos completos (`Info.plist`, `PrivacyInfo.xcprivacy`, `AndroidManifest.xml`, `build.gradle`, `network_security_config.xml`). | `mobile/ios/Runner/*`, `mobile/android/app/*` |
| `GOOGLE-TARGET-API` (API 36) | Android | Critical (preventivo) | Configurado `compileSdk = 36` y `targetSdk = 36` cumpliendo el piso de Google Play vigente desde agosto 2026. | `mobile/android/app/build.gradle` |
| `APPLE-PRIVACY-MANIFEST` & `ITSAppUsesNonExemptEncryption` | iOS | Critical (preventivo) | Creado `PrivacyInfo.xcprivacy` con códigos aprobados (`C617.1` para SQLite y `CA92.1`) y `ITSAppUsesNonExemptEncryption = false`. | `mobile/ios/Runner/PrivacyInfo.xcprivacy`, `Info.plist` |
| `APPLE-2.1-STAGING-BACKEND` | iOS / Android | Critical | `localhost` / `10.0.2.2` restringido estrictamente a `kDebugMode` y `<domain-config>` local; release apunta por defecto a HTTPS (`API_BASE_URL`). | `mobile/lib/data/sync_service.dart`, `network_security_config.xml` |
| `GOOGLE-MISSING-PRIVACY-POLICY` / Apple 5.1.1 | iOS / Android | High | Se publicó `PRIVACY_POLICY.md`, se agregó pantalla in-app **Privacidad y Datos** con opción de borrado local SQLite y referencia `privacyPolicyUrl`. | `PRIVACY_POLICY.md`, `mobile/lib/screens/privacy_policy_screen.dart` |
| `APPLE-2.3-KEYWORD-FORMAT` | Apple Metadata | Low | Eliminadas palabras duplicadas de `keywords.txt` respecto a `name.txt` y `subtitle.txt`. | `mobile/metadata/es-ES/keywords.txt` |

---

## 3. Verificaciones Manuales de Consola (No automatizables por código)

Registradas en [`mobile/.app-review-readiness.json`](./mobile/.app-review-readiness.json) y [`mobile/REVIEW-NOTES.md`](./mobile/REVIEW-NOTES.md):

| Check | Estado | Detalle |
|---|---|---|
| `demo_account` | `n/a` | Sin login ni creación de cuentas; los 6 pilotos y 5 circuitos son jugables al instante. |
| `account_deletion_device_test` | `n/a` | Sin cuentas de usuario; incluye borrado de tiempos locales SQLite en la pantalla *Privacidad*. |
| `iap_reachable_by_reviewer` | `n/a` | 100% gratuita, sin compras in-app, suscripciones ni cajas pagas. |
| `privacy_labels_match_runtime` | `pass` | Sin datos personales, sin anuncios, sin SDKs de rastreo (`NSPrivacyTracking = false`). |
| `review_notes` | `pass` | Notas completas en `mobile/REVIEW-NOTES.md`. |
| `APPLE-2.3-AGE-RATING-2026` | `todo` (Consola) | Responder cuestionario de edad 2026 en App Store Connect (clasificación sugerida: **4+ / Everyone**). |
| `GOOGLE-12-TESTER-RULE` | `todo` (Consola) | Si es cuenta personal nueva en Google Play, completar prueba cerrada de 12 testers por 14 días. |
| `live_backend` | `todo` (Despliegue) | Desplegar el backend Rust (`backend/`) en un dominio HTTPS público antes de enviar a revisión. |
| `screenshots_match_build` | `todo` (Consola) | Capturar pantallazos reales de la compilación final en iPhone/iPad/Android. |

---

## 4. Fechas Regulatorias Relevantes (Próximos 90 días)

Según el `deadline-checker` del rule pack `v2.6.0` (al `2026-12-23`):
- **2027-01-01 (Crítico — Android Global):** Verificación de identidad de desarrollador Android.
- **2027-01-01 (Crítico — EE. UU. / CA AB 1043, AL HB 161):** Reglas estatales de verificación de edad en tiendas.
- **2027-01-12 (Alto — Apple Global):** Nuevos descriptores del cuestionario de edad en App Store Connect.
- **2027-02-01 (Crítico — Google Play EEA/UK):** Declaración de estado de comerciante (*trader status*) si se distribuye en Europa/Reino Unido.
- **2027-02-15 (Alto — Google Play Global):** Umbrales técnicos de memoria, bitmaps y optimización DEX.
