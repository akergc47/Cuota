<p align="center">
  <img src="docs/images/banner.png" alt="Cuota" width="100%">
</p>

<h1 align="center">Cuota</h1>

<p align="center">
  <b>Control de suscripciones, recibos y gastos compartidos para iPhone.</b><br>
  Avisos antes de cada cobro, calendario, widgets interactivos y todo guardado en tu teléfono.
</p>

<p align="center">
  <a href="https://intradeus.github.io/http-protocol-redirector?r=sidestore://source?url=https://github.com/TU_USUARIO/Cuota/releases/latest/download/altstore-source.json"><img src="https://img.shields.io/badge/Instalar_con-SideStore-7C5CFF?style=for-the-badge&logo=apple&logoColor=white" alt="Instalar con SideStore"></a>
  &nbsp;
  <a href="https://intradeus.github.io/http-protocol-redirector?r=altstore://source?url=https://github.com/TU_USUARIO/Cuota/releases/latest/download/altstore-source.json"><img src="https://img.shields.io/badge/Instalar_con-AltStore-1C9C84?style=for-the-badge&logo=apple&logoColor=white" alt="Instalar con AltStore"></a>
  &nbsp;
  <a href="https://github.com/TU_USUARIO/Cuota/releases/latest/download/Cuota.ipa"><img src="https://img.shields.io/badge/Descargar-.ipa-111111?style=for-the-badge&logo=github&logoColor=white" alt="Descargar IPA"></a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-17%2B-black?logo=apple" alt="iOS 17+">
  <img src="https://img.shields.io/badge/SwiftUI-100%25-F05138?logo=swift&logoColor=white" alt="SwiftUI">
  <img src="https://img.shields.io/badge/idioma-español-7C5CFF" alt="Español">
  <img src="https://img.shields.io/badge/anuncios-0-34C759" alt="Sin anuncios">
</p>

---

## ¿Qué es Cuota?

Cuota es una cartera para todo lo que pagas de forma recurrente: Netflix, Spotify, la luz, el internet, el gimnasio, la renta o ese concierto que pagaste por adelantado. Te dice **cuánto gastas al mes y al año**, **qué se cobra pronto** y **quién te debe** en los planes que compartes, y te avisa antes de que llegue el cargo.

- 🔒 **Privada:** los datos se guardan solo en tu iPhone. No se conecta a tu banco, no pide contraseñas y no mueve dinero.
- 💱 **Multimoneda:** cada suscripción puede estar en su moneda y se convierte sola a la tuya con el tipo de cambio del día.
- 🧾 **No solo suscripciones:** también recibos del hogar (con monto variable) y gastos únicos.

> Las imágenes de este README son ilustraciones de la interfaz.

---

## Pantalla de inicio

<table>
  <tr>
    <td width="50%" align="center"><img src="docs/images/baraja.png" width="300"><br><b>Baraja</b></td>
    <td width="50%" align="center"><img src="docs/images/cartera.png" width="300"><br><b>Cartera</b></td>
  </tr>
</table>

**El encabezado** muestra tu gasto mensual (tócalo para ver el anual), lo que falta por pagar este mes, lo que te deben y lo que podrías ahorrar.

**Filtros rápidos:** Todas · Otra moneda · Pruebas · Compartidas · Hogar · Únicos · Poco uso · Vencidos.

**9 estilos para ver tus gastos** (botón ☰ arriba a la izquierda):

| Estilo | Para qué sirve |
|---|---|
| **Baraja** | Pasas tus suscripciones como cartas. Abajo aparece el detalle de la carta del centro: cuánto pagas tú, el promedio al mes, los próximos 3 cobros y con qué pagas. |
| **Cartera** | Tarjetas apiladas como en Wallet, con el monto y la fecha a la vista. |
| **Lista** | Clásica y ordenada, con la fecha del cobro en colores según la urgencia. |
| **Compacta** | Muchas a la vez en una sola línea cada una. |
| **Cuadrícula** | Mosaicos de dos columnas con la cuenta regresiva en días. |
| **Barras** | Cada barra mide lo que pesa la suscripción en tu gasto del mes. |
| **Mosaico** | Mapa de cuadros: el más grande es el que más te cuesta. |
| **Línea de tiempo** | Cobros agrupados por “Esta semana”, “La próxima semana” y cada mes. |
| **Mazo** | Desliza la carta de arriba para pasar a la siguiente. |

El botón 👁 activa el **modo privado**, que oculta todos los montos en la app y en los widgets.

---

## Cada suscripción

<table>
  <tr>
    <td width="50%" align="center"><img src="docs/images/detalle.png" width="300"><br><b>Menú rápido (mantén presionado)</b></td>
    <td width="50%" valign="top">

**Al mantener presionada** cualquier tarjeta aparece un menú con:

- ✅ **Marcar como pagado** / **Deshacer último pago**
- ⏸ **Pausar** o **Marcar como cancelada**
- 📊 **¿Cuánto la usas?** — *La uso mucho*, *A veces* o *Casi no la uso*. Con esto Cuota calcula cuánto podrías ahorrar.
- 📄 **Duplicar**

**Al abrirla** ves botones para:

- 📅 **Añadir al Calendario** del iPhone, con alarmas
- ☑️ **Añadir a Recordatorios**
- 🌐 Abrir el sitio para administrarla o cancelarla
- 📤 Compartir el resumen

Además: cuenta regresiva, próximos 6 cobros, historial de pagos, **historial de cambios de precio** y cuánto llevas pagado en total.

</td>
  </tr>
</table>

### Lo que puedes registrar

- **Tipos:** suscripción, recibo del hogar o gasto único.
- **Frecuencia:** semanal, cada 2 semanas, mensual, **bimestral** (ideal para la luz), trimestral, semestral, anual o personalizada.
- **Monto variable:** al marcar el pago se pide el monto real, y para tus totales se usa el promedio.
- **Pruebas gratis:** te avisa antes de que terminen para que decidas si la cancelas.
- **Pago automático o manual:** los manuales que no marcas como pagados aparecen como **vencidos**.
- **Método de pago:** tarjeta, PayPal, Apple Pay, Mercado Pago, transferencia o efectivo, con su detalle (“Visa •••• 1234”).
- **Ícono propio:** iniciales, símbolo, emoji o una imagen de tus fotos, y cualquier color.
- **Catálogo de más de 100 servicios:** streaming, música, IA, videojuegos, telefonía e internet, gimnasios y servicios del hogar.
- **Importar desde una captura:** toma captura de *Ajustes › tu nombre › Suscripciones*, de un estado de cuenta o de un correo de cobro, y Cuota lee los servicios y precios. El texto se lee en el propio iPhone.

---

## Avisos, Calendario y Recordatorios

<table>
  <tr>
    <td width="50%" align="center"><img src="docs/images/bloqueo.png" width="300"><br><b>Pantalla bloqueada</b></td>
    <td width="50%" valign="top">

**Notificaciones**
- 7, 3 y 1 día antes de cada cobro, y el mismo día. Puedes cambiar los días y la hora, en general o para cada suscripción.
- Aviso antes de que termine una prueba gratis.
- Insiste con los pagos **vencidos**.
- **Resumen semanal** los lunes.
- Botones en la notificación: **Marcar como pagado** y **Recordarme mañana**.
- Número en el ícono de la app con los cobros de hoy.

**Calendario del iPhone**
Crea un calendario llamado *Cuota* con los cobros de los próximos 12 meses, con alarma el día anterior y el mismo día. Se actualiza solo cuando cambias algo.

**App Recordatorios**
Un recordatorio que se repite por cada suscripción.

</td>
  </tr>
</table>

---

## Widgets

<table>
  <tr>
    <td width="50%" align="center"><img src="docs/images/widgets.png" width="300"><br><b>Pantalla de inicio</b></td>
    <td width="50%" valign="top">

| Widget | Tamaños | Qué hace |
|---|---|---|
| **Cuota** | Pequeño, mediano, grande | Se configura (mantén presionado › *Editar widget*): próximos cobros, pendientes, quién te debe o gasto del mes, en 4 estilos. Sus botones **marcan pagos**, pasan al siguiente cobro y abren **Agregar**. |
| **Próximo cobro** | Pantalla bloqueada | Cuenta regresiva y botón para marcar pagado. |
| **Agregar gasto** | Pequeño y pantalla bloqueada | Abre Cuota directo en agregar. |
| **Nuevo gasto** (control) | Centro de Control / botones de la pantalla bloqueada (iOS 18) | Un toque y estás registrando un gasto. |

Los widgets se actualizan solos cada día y cada vez que cambias algo.

**Siri y Atajos:** di *“Agregar gasto en Cuota”* para registrar un gasto sin abrir la app. También funciona con el botón de Acción.

</td>
  </tr>
</table>

---

## Estadísticas y gastos compartidos

<table>
  <tr>
    <td width="50%" align="center"><img src="docs/images/estadisticas.png" width="300"><br><b>Estadísticas</b></td>
    <td width="50%" align="center"><img src="docs/images/compartidos.png" width="300"><br><b>Compartidos</b></td>
  </tr>
</table>

**Estadísticas**
- Gasto por categoría, mes a mes (los meses pasados y la proyección) y por método de pago.
- Las 5 suscripciones que más cuestan.
- Suscripciones que **subieron de precio**.
- **Ahorro:** lo que ya ahorras por las que cancelaste, lo ahorrado hasta hoy y lo que **podrías ahorrar** con las que marcaste como *Casi no la uso* o *A veces*.
- **Presupuesto mensual** con barra de avance.

**Compartidos**
- Indica cuánto te paga cada persona por cobro o divide en partes iguales.
- Lleva quién ya pagó cada periodo, con un toque.
- **Recordar:** manda por WhatsApp o mensaje un resumen de lo que te deben.

---

## Personalización

<p align="center"><img src="docs/images/iconos.png" alt="Íconos de la app" width="90%"></p>

- **8 íconos de app**
- **3 acabados de tarjeta:** Sólido, Degradado y **Liquid Glass** (iOS 26; en versiones anteriores, vidrio esmerilado)
- **9 fondos**, uno de ellos animado
- Color de acento, modo claro u oscuro y mostrar u ocultar centavos
- Orden por fecha de cobro, manual (arrastrando), A–Z, categoría o precio

---

## Seguridad y respaldo

- **Bloqueo con Face ID.**
- **Respaldo** en un archivo `.json` que puedes guardar en iCloud Drive o mandarte por correo, y restaurarlo cuando quieras.
- **Respaldo automático diario** en *Archivos › En mi iPhone › Cuota › Respaldos*, con las últimas 10 copias.
- **Exportar a Excel (CSV)**: tus suscripciones y tu historial de pagos, con acentos correctos.

---

## Instalación

### Opción 1 · SideStore o AltStore (recomendada, con actualizaciones)

1. Toca **Instalar con SideStore** o **Instalar con AltStore** al inicio de esta página. Se agregará la fuente de Cuota.
2. En la app, abre la fuente e instala **Cuota**.
3. Cuando salga una versión nueva, SideStore o AltStore te mostrará **Actualizar**. Tus datos se conservan.

Si el botón no abre la app, agrega la fuente a mano con este enlace:

```
https://github.com/TU_USUARIO/Cuota/releases/latest/download/altstore-source.json
```

También puedes hacerlo desde la propia Cuota: **Ajustes › Actualizaciones › Agregar a SideStore / AltStore**.

### Opción 2 · Archivo .ipa

Descarga [`Cuota.ipa`](https://github.com/TU_USUARIO/Cuota/releases/latest) e instálalo con Sideloadly, AltStore, SideStore o tu herramienta favorita.

### Permisos que pide

| Permiso | Para qué |
|---|---|
| Notificaciones | Avisos antes de cada cobro |
| Calendarios | Poner los cobros en tu calendario |
| Recordatorios | Crear recordatorios de pago |
| Fotos | Elegir una captura para importar o una imagen como ícono |
| Face ID | Bloquear la app |

---

## Compilar tú mismo

El proyecto se genera con [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
xcodegen generate
open Cuota.xcodeproj
```

**Con GitHub Actions:** cada *push* a `main` ejecuta `.github/workflows/build-ipa.yml`, que:

1. compila la app sin firmar con el Xcode más reciente,
2. publica una **Release** (`build-N`) con `Cuota.ipa`,
3. genera `altstore-source.json` para SideStore/AltStore,
4. deja dentro de la app el nombre del repositorio, para que Cuota sepa dónde buscar actualizaciones.

> El repositorio debe ser **público** para que SideStore/AltStore puedan descargar las versiones.

### Estructura

```
App/        Vistas, servicios (notificaciones, calendario, lectura de capturas, respaldos) y recursos
Shared/     Modelo de datos, cálculo de cobros, almacenamiento e intents (app + widgets)
Widget/     Widgets y control
scripts/    Íconos y fuente de AltStore/SideStore
docs/       Imágenes de este README
```

---

## Privacidad

Cuota no tiene servidor ni cuentas. Solo se conecta a internet para descargar el tipo de cambio del día y, si lo activas, revisar si hay una versión nueva en GitHub. Nada de lo que registras sale de tu teléfono.
