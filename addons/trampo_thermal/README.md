# TrampoThermal (Fase 3 — Ponte Térmica & ADPF)

Plugin nativo opcional consumido por `res://world/view/thermal_bridge.gd` (singleton `"TrampoThermal"`).
Sem o binário compilado, o jogo continua funcionando normalmente usando apenas medição real de CPU/GPU (`RenderingServer`).

## Android (ADPF: Thermal API + Performance Hint API)
1. Copie `android/build/libs/release/godot-lib.release.aar` para `addons/trampo_thermal/android/libs/`.
2. Compile o módulo Android (`assembleRelease`) usando Gradle/Android Studio e copie o `.aar` gerado para `android/build/libs/release/` (ou registre como plugin Godot v2 em `addons/trampo_thermal/`).
3. Requisitos mínimos de API (todos com *fallback* seguro):
   - `getThermalLevel()` — Android 10 (API 29+)
   - `getThermalHeadroom(10)` — Android 11 (API 30+)
   - `reportWorkDuration(actualNs, targetNs)` — Android 12 (API 31+, `PerformanceHintManager`)

## iOS (`NSProcessInfo.thermalState`)
1. Após exportar o projeto Xcode, adicione `ios/trampo_thermal_ios.mm` ao target principal.
2. Chame `register_trampo_thermal_ios()` na inicialização do app e `unregister_trampo_thermal_ios()` no encerramento.
3. O retorno de `getThermalHeadroom()` é `-1.0`, então `ThermalBridge` usa automaticamente `getThermalLevel()` (`0 nominal`, `1 fair`, `2 serious`, `3 critical`).
