# Cuota — control de suscripciones para iPhone

App nativa en SwiftUI (iOS 17 o posterior) que replica todas las funciones de “Sublet: Subscription Tracker”, incluidas las de pago, con nombre, íconos y diseños propios, y agrega Calendario, Recordatorios, estadísticas y más.

Todo está desbloqueado: suscripciones ilimitadas, importar desde capturas, respaldos, todos los estilos, fondos e íconos.

---

## Cómo obtener el .ipa (igual que con Onda)

1. Crea un repositorio nuevo en GitHub (por ejemplo `Cuota`) y sube **todo el contenido de esta carpeta**, incluida la carpeta oculta `.github`.
2. En GitHub entra a **Actions › Compilar IPA › Run workflow** (también corre solo con cada *push* a `main`).
3. Cuando termine (≈ 6–10 min), abre la ejecución y descarga **Cuota-ipa** (viene en un .zip con `Cuota.ipa` dentro).
4. Instálalo en tu iPhone con el mismo método que usaste para Onda (Sideloadly, AltStore, etc.).

El workflow instala XcodeGen, genera el proyecto desde `project.yml`, compila sin firmar con el Xcode más nuevo del servidor y empaqueta el `.ipa`. Si algo falla, el paso “Mostrar errores si falló” imprime las líneas de error.

### Si quieres abrirlo en una Mac
```bash
brew install xcodegen
xcodegen generate
open Cuota.xcodeproj
```

### Widget y App Group
El widget lee los datos a través del App Group `group.com.cuota.app`. El workflow incrusta ese permiso en el binario con `ldid`. Si tu herramienta de instalación no respeta App Groups, la app funciona igual y el widget mostrará “Abre Cuota para activar el widget”. En **Ajustes › Acerca de** la app te dice si el widget quedó conectado.

Con una Apple ID gratuita, la app y el widget cuentan como 2 identificadores de app.

---

## Actualizar sin reinstalar a mano

Cada vez que subes cambios a GitHub, el workflow compila y publica una versión nueva en **Releases** junto con una “fuente” para **SideStore** o **AltStore**.

1. El repositorio debe ser **público** (si es privado, SideStore/AltStore no pueden descargar el archivo).
2. Instala Cuota una vez con SideStore o AltStore.
3. En Cuota ve a **Ajustes › Actualizaciones › Agregar a SideStore** (o AltStore). También puedes copiar el enlace:
   `https://github.com/TU_USUARIO/TU_REPO/releases/latest/download/altstore-source.json`
4. Desde entonces, cuando haya versión nueva, Cuota te avisa y SideStore/AltStore la instala con un toque. Tus datos se conservan.

iOS no permite que una app instalada por fuera de la App Store se reemplace a sí misma, por eso la instalación la hace SideStore/AltStore.

## Widgets

- **Cuota** (pequeño, mediano, grande): mantén presionado › *Editar widget* para elegir qué muestra (próximos cobros, pendientes, quién te debe o gasto del mes), el estilo y si lleva botones. Los botones marcan pagos, pasan al siguiente cobro y abren “Agregar”.
- **Próximo cobro** (pantalla bloqueada): cuenta regresiva y botón para marcar pagado.
- **Agregar gasto** (inicio y pantalla bloqueada): abre Cuota directo en agregar.
- **Control “Nuevo gasto”** (iOS 18): para el Centro de Control o los botones de la pantalla bloqueada.
- Se actualizan solos cada medianoche y cada vez que cambias algo.
- Siri / Atajos: “Agregar gasto en Cuota” registra un gasto sin abrir la app.

## Funciones de la app original (todas incluidas)

| Original | En Cuota |
|---|---|
| Cartera de suscripciones con costo y renovación | Pestaña Inicio con 5 estilos de tarjetas |
| Recordatorios 7, 3 y 1 día antes + pruebas gratis | Configurables, y además el mismo día y para cada suscripción |
| Hora del recordatorio (9:00 por defecto) | Ajustes › Notificaciones |
| Conversión de moneda al tipo de cambio del día | 69 monedas, búsqueda por 82 países, tasas en vivo |
| Estimación de ahorro | Ahorro por cancelaciones, ahorro acumulado y ahorro posible |
| Gastos compartidos: quién debe y quién pagó | Pestaña Compartidos, por persona y por periodo |
| Datos solo en el teléfono, sin banco ni anuncios | Igual; solo descarga los tipos de cambio |
| Pro: ilimitadas, importar captura, respaldo | Todo incluido |
| Estilo Mazo (deslizar tarjetas) | Estilo “Mazo” |
| Estilo Degradado y nuevos íconos | Superficie “Degradado” y 8 íconos de app |
| Liquid Glass (iOS 26) | Superficie “Liquid Glass” (vidrio esmerilado en iOS 17–18) |
| Tarjetas en cuadrícula o barras, nuevos fondos | Estilos “Cuadrícula” y “Barras”, 9 fondos (uno animado) |
| Tarjeta de gasto dividida por color con logos | “¿A dónde se va?”, por servicio o por categoría |
| Encabezado con gasto mensual/anual, ahorro y lo que te deben | Encabezado (toca el monto para ver anual) |
| Íconos en los días de cobro del calendario | Pestaña Calendario |
| Recibos del hogar, pagos variables con deshacer, gastos únicos | Tres tipos; “Deshacer último pago” |
| Ícono personalizado | Iniciales, símbolo, emoji o imagen de tus fotos |
| Sección de canceladas (fuera del total y del calendario) | Sí |
| Ordenar por fecha, manual, A–Z, categoría | Y también por precio |
| Widgets y cuenta regresiva el día de cobro | Widgets de inicio y de pantalla bloqueada |
| Método de pago visible | Tipo de pago + detalle (“Visa •••• 1234”) |
| Suscripciones de $0 | Permitidas |

## Lo que se agregó

- **Calendario del iPhone**: crea un calendario “Cuota” con cada cobro de los próximos 12 meses y alarmas; se actualiza solo.
- **App Recordatorios**: un recordatorio repetitivo por suscripción.
- **Notificaciones con botones**: “Marcar como pagado” y “Recordarme mañana” desde el aviso.
- **Seguimiento**: avisos de pagos vencidos, resumen semanal los lunes y globo con los cobros de hoy en el ícono.
- **Estadísticas**: gráficas por categoría, mes a mes (pasado y proyección), por método de pago, las más caras y aumentos de precio.
- **Historial de precios**: si editas el monto, se registra el cambio.
- **“¿Cuánto la usas?”**: marca las que casi no usas y te dice cuánto ahorrarías.
- **Presupuesto mensual** con barra de avance.
- **Recordar a quien te debe**: mensaje listo para WhatsApp/SMS con lo pendiente.
- **Ciclo bimestral** (recibos de la CFE) y catálogo con más de 100 servicios, incluidos los de México.
- **Bloqueo con Face ID**.
- **Exportar a Excel (CSV)** de suscripciones e historial de pagos, y respaldos automáticos diarios en Archivos.

## Lo que no se incluyó

- La tarjeta para Apple Watch: requiere otra app y otra firma.
- Idiomas inglés y portugués: la interfaz está en español.

## Estructura

```
project.yml                  Proyecto (XcodeGen)
.github/workflows/           Compilación del .ipa
Shared/                      Modelo, cálculo de cobros, almacenamiento (app + widget)
App/                         App: servicios (notificaciones, calendario, OCR, respaldos) y vistas
Widget/                      Widgets
scripts/make_icons.py        Regenera los íconos
```
