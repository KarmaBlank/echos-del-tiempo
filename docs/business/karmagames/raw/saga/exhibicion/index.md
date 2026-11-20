# Exhibición: CPU contra CPU de nivel alto

Partidas jugadas por la CPU de exhibición de Saga of Tower (`ExhibitionCpu`, rama `cpu/exhibicion` del juego): neutral con wavedash, waveland, dash dance y salto corto; rutas de combo sin repetir la anterior; parry, roll, tech y DI con fallas a propósito.
Se jugaron 108 partidas (las 36 parejas de los 6 personajes × 3 semillas) y se eligieron los tramos con el detector de momentos. Filtro: como mucho 1 golpe al aire, sin quedarse quieto más de 40 cuadros y sin repetir la secuencia de combo de otro clip. Se descartaron 2 tramos a mano porque eran varios intercambios y no un solo combo. Los 3 primeros (crossup y wavedash a través de proyectil) son de una segunda tanda de 108 partidas, ya con esas dos técnicas en la CPU.

Formato: 1920×1080, 60 fps, H.264 yuv420p, HUD en inglés sin medidor de súper, audio de golpes del juego. Los `.sotr` están en `saga-of-tower/build/video/exhibicion/` (clips de la primera tanda) y `build/video/exhibicion2/` (los 3 primeros); para regenerarlos: `flutter test tool/exhibition_matches_test.dart --dart-define=SEEDS=3`.

Ojo: los conteos de golpes salen del detector; un golpe múltiple (dair, dash attack de Brisa) cuenta cada impacto.

| Clip | Partida | Cuadros | Dur. | Qué pasa | Nota |
|---|---|---|---|---|---|
| `saga_ex_crossup_hollin_vs_bruno.mp4` | `hollin_vs_bruno_s85.sotr` | 1290–1600 | 5.2 s | crossup: Hollín salta por encima de Bruno, cae del otro lado (los dos se dan vuelta) y pega con nair; sigue un combo de 10 golpes (nair utilt fair dair×5 ustrong×2) | 5 |
| `saga_ex_crossup_pompa_vs_kael.mp4` | `pompa_vs_kael_s38.sotr` | 4120–4400 | 4.7 s | crossup: Pompa cruza a Kael con fair y sigue un combo de 10 golpes (fair dair×5 utilt nair fair fairStrong) | 4 |
| `saga_ex_wavedash_proyectil_pompa_vs_hollin.mp4` | `hollin_vs_pompa_s80.sotr` | 2530–2800 | 4.5 s | Hollín tira el misil; Pompa lo atraviesa con wavedash (intangible) y castiga con agarre: uthrow utilt uair | 5 |
| `saga_ex_combo_kael_vs_hollin.mp4` | `hollin_vs_kael_s76.sotr` | 7346–7697 | 5.8 s | kael: combo de 10 golpes, 8 distintos, 60 de daño (jab utilt nair fair uair nair uair uairStrong ustrong nairStrong); con 7 cancels, 4 wavedash | 5 |
| `saga_ex_combo_brisa_vs_acero.mp4` | `acero_vs_brisa_s96.sotr` | 499–997 | 8.3 s | brisa: combo de 13 golpes, 5 distintos, 26 de daño (uair uair nair nair nair nair fthrow fthrow uthrow nair uair nair uairStrong); con 4 cancels | 4 |
| `saga_ex_combo_pompa_vs_hollin.mp4` | `pompa_vs_hollin_s50.sotr` | 6921–7224 | 5.0 s | pompa: combo de 12 golpes, 6 distintos, 44 de daño (fthrow utilt uair fair dair dair dair dair dair utilt fair fairStrong); con 6 cancels, 4 wavedash | 5 |
| `saga_ex_combo_bruno_vs_kael.mp4` | `kael_vs_bruno_s11.sotr` | 4575–4999 | 7.1 s | bruno: combo de 7 golpes, 7 distintos, 61 de daño (jab ftilt fstrong uthrow ustrong uair fair); con 4 cancels, 7 wavedash | 4 |
| `saga_ex_combo_hollin_vs_acero.mp4` | `acero_vs_hollin_s104.sotr` | 1028–1298 | 4.5 s | hollin: combo de 6 golpes, 5 distintos, 35 de daño (jab dtilt nspecial jab utilt sspecial); con 3 cancels, 4 wavedash | 3 |
| `saga_ex_combo_acero_vs_hollin.mp4` | `hollin_vs_acero_s90.sotr` | 5717–5945 | 3.8 s | acero: combo de 8 golpes, 7 distintos, 38 de daño (dtilt dspecial jab jab jab2 jab3 ftilt sspecial); con 3 cancels, 3 wavedash | 3 |
| `saga_ex_combo_kael_vs_bruno.mp4` | `kael_vs_bruno_s12.sotr` | 4244–4610 | 6.1 s | kael: combo de 9 golpes, 8 distintos, 44 de daño (jab ftilt sspecial dthrow dthrow grabbing uthrow nair fairStrong); con 3 cancels, 5 wavedash | 5 |
| `saga_ex_combo_pompa_vs_acero.mp4` | `acero_vs_pompa_s100.sotr` | 2792–3075 | 4.7 s | pompa: combo de 10 golpes, 7 distintos, 39 de daño (fair dair dair dair dair nair ustrong utilt uair fairStrong); con 5 cancels, 5 wavedash | 5 |
| `saga_ex_combo_pompa_vs_hollin_2.mp4` | `pompa_vs_hollin_s51.sotr` | 2943–3239 | 4.9 s | pompa: combo de 9 golpes, 6 distintos, 61 de daño (uthrow utilt nair uair nair uair uairStrong uair nairStrong); con 6 cancels, 5 wavedash | 4 |
| `saga_ex_combo_brisa_vs_brisa.mp4` | `brisa_vs_brisa_s24.sotr` | 2974–3329 | 5.9 s | brisa: combo de 10 golpes, 6 distintos, 29 de daño (fair uthrow utilt uair uair nair nair nair nair fthrow); con 4 cancels, 4 wavedash | 4 |
| `saga_ex_combo_brisa_vs_bruno.mp4` | `brisa_vs_bruno_s31.sotr` | 4527–4782 | 4.2 s | brisa: combo de 10 golpes, 6 distintos, 33 de daño (dair utilt uair nair nair nair nair nair fair fairStrong); con 5 cancels, 4 wavedash | 4 |
| `saga_ex_combo_kael_vs_brisa.mp4` | `brisa_vs_kael_s20.sotr` | 456–742 | 4.8 s | kael: combo de 8 golpes, 6 distintos, 59 de daño (utilt nair fair uair nair uair uairStrong ustrong); con 7 cancels, 1 wavedash | 4 |
| `saga_ex_combo_brisa_vs_kael.mp4` | `brisa_vs_kael_s21.sotr` | 4263–4689 | 7.1 s | brisa: combo de 9 golpes, 6 distintos, 27 de daño (dtilt dashAttack dashAttack dashAttack uthrow nair uair nair uairStrong); con 3 cancels, 7 wavedash | 4 |
| `saga_ex_combo_kael_vs_kael.mp4` | `kael_vs_kael_s3.sotr` | 4872–5183 | 5.2 s | kael: combo de 8 golpes, 6 distintos, 48 de daño (jab ftilt sspecial ftilt utilt utilt uair fairStrong); con 5 cancels, 4 wavedash | 4 |
| `saga_ex_remontada_acero_vs_pompa.mp4` | `acero_vs_pompa_s99.sotr` | 2525–3065 | 9.0 s | remontada: acero iba 60% abajo y gana el round 1 | 4 |
| `saga_ex_remontada_pompa_vs_acero.mp4` | `pompa_vs_acero_s53.sotr` | 3474–4014 | 9.0 s | remontada: pompa iba 47% abajo y gana el round 2 | 4 |
| `saga_ex_remontada_bruno_vs_bruno.mp4` | `bruno_vs_bruno_s67.sotr` | 3238–3778 | 9.0 s | remontada: bruno iba 46% abajo y gana el round 2 | 4 |
| `saga_ex_neutral_brisa_vs_hollin.mp4` | `brisa_vs_hollin_s33.sotr` | 8940–9240 | 5.0 s | intercambio en neutral: 13 wavedash, 1 waveland, 0 parry, 0 roll por detrás, 1 counter | 3 |
| `saga_ex_neutral_acero_vs_bruno.mp4` | `acero_vs_bruno_s101.sotr` | 5220–5520 | 5.0 s | intercambio en neutral: 9 wavedash, 1 waveland, 0 parry, 1 roll por detrás, 1 counter | 3 |
| `saga_ex_neutral_hollin_vs_acero.mp4` | `hollin_vs_acero_s91.sotr` | 3300–3600 | 5.0 s | intercambio en neutral: 12 wavedash, 0 waveland, 0 parry, 0 roll por detrás, 1 counter | 3 |
| `saga_ex_neutral_kael_vs_brisa.mp4` | `kael_vs_brisa_s7.sotr` | 7320–7620 | 5.0 s | intercambio en neutral: 8 wavedash, 2 waveland, 0 parry, 0 roll por detrás, 1 counter | 3 |
| `saga_ex_neutral_acero_vs_acero.mp4` | `acero_vs_acero_s108.sotr` | 4020–4320 | 5.0 s | intercambio en neutral: 10 wavedash, 1 waveland, 0 parry, 0 roll por detrás, 1 counter | 3 |
| `saga_ex_neutral_brisa_vs_acero.mp4` | `brisa_vs_acero_s37.sotr` | 840–1140 | 5.0 s | intercambio en neutral: 7 wavedash, 2 waveland, 0 parry, 0 roll por detrás, 1 counter | 3 |
| `saga_ex_cierre_bruno_vs_hollin.mp4` | `bruno_vs_hollin_s69.sotr` | 3172–3592 | 7.0 s | round 1 cerrado: bruno gana con 3% de vida | 3 |
| `saga_ex_cierre_acero_vs_bruno.mp4` | `bruno_vs_acero_s71.sotr` | 1867–2287 | 7.0 s | round 1 cerrado: acero gana con 4% de vida | 3 |
| `saga_ex_cierre_bruno_vs_acero.mp4` | `acero_vs_bruno_s102.sotr` | 7157–7577 | 7.0 s | round 3 cerrado: bruno gana con 7% de vida | 3 |
