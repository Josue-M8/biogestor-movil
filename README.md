# BioGestor móvil

Versión para celular (Android) de BioGestor, hecha con **Flutter**. Usa la misma matemática que la app de escritorio (`biogestor_python`).

## Pantallas
- **Panel:** la carga del lote (toca la tarjeta de arriba para cambiar el residuo, la masa, el agua, la temperatura y los días), el biogás acumulado ∫₀ᵗ q dt, la curva q(t) con el área sombreada (toca o arrastra para cambiar el día; ▶ reproduce el lote), los indicadores y la recomendación de cuándo vaciar.
- **Sensor:** lecturas diarias simuladas; volumen con la regla del trapecio y con Simpson, comparado con la integral exacta.
- **Cómo se calcula:** los 10 cálculos paso a paso con los números del lote.
- **Ver fórmula:** cada tarjeta abre el cálculo con los datos que pusiste.
- **Modo claro/oscuro:** botón arriba a la derecha. La app recuerda el modo y la carga.

## Archivos
| Archivo | Qué tiene |
|---|---|
| `lib/modelo.dart` | El modelo matemático y las fórmulas con tus datos |
| `lib/graficas.dart` | Las gráficas (área bajo la curva, trapecios) |
| `lib/main.dart` | Las pantallas |
| `lib/tema.dart` | Colores del modo oscuro y claro |
| `test/widget_test.dart` | Pruebas: V(15) = 1747.08 L con 20 kg de comida a 32 °C |

## Comandos
```
flutter test                 # pruebas del modelo
flutter run                  # con el celular conectado por USB
flutter build apk --release  # genera build/app/outputs/flutter-apk/app-release.apk
```
`android/gradle.properties` fija el JDK 21 porque Gradle 8.12 no funciona con Java 26.
