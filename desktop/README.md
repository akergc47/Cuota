# Cuota para PC

La versión de escritorio de Cuota para Windows 10 y 11. Está hecha con **Tauri 2**: el núcleo en **Rust** guarda los datos, hace respaldos, abre archivos y enlaces y manda los avisos de Windows, y la interfaz es HTML, CSS y JavaScript sin dependencias. Por eso el instalador pesa unos pocos MB.

## Qué trae

- **Personal:** Gastos con seguimiento de pagos semanal, mensual y anual; Presupuestos; Calendario unificado; Estadísticas; Ahorro.
- **Gastos:** los 9 estilos del iPhone (Baraja, Cartera, Lista, Compacta, Cuadrícula, Barras, Mosaico, Línea de tiempo y Mazo, en `ui/js/tarjetas.js`), clic derecho con acciones rápidas, catálogo de servicios (`ui/js/catalogo.js`), ajustes para gastar menos y cambios de precio.
- **Estudio:** Pedidos y citas con cotizador y fotos de referencia; Clientes con seguimiento de pedidos; Cobros; Consumibles con búsqueda y fechas de restock; Costos y ganancias; Portafolio con modo Presentar; Tutoriales para practicar dibujo y tatuaje.
- **Sincronización con el iPhone:** se vincula una vez con un código QR. Después, cada gasto, pago, dibujo o tatuaje que agregas, cambias o borras en uno aparece solo en el otro, mientras los dos estén en el mismo Wi-Fi y Cuota esté abierta en la PC. Si se cambia lo mismo en los dos, se queda el cambio más reciente. Detalles en `ui/js/sync.js`.
- **Configuración:** importar y exportar el respaldo del iPhone en el mismo formato, CSV para Excel, avisos de Windows e inicio con Windows.

## Datos

- Instalada: `%APPDATA%\com.akergc47.cuota\cuota-data.json`. Antes del primer cambio de cada día se guarda en `Respaldos` cómo estaban los datos (se guardan 10) y se pueden restaurar desde Configuración. Si el archivo se daña, se guarda aparte y la app no escribe encima hasta que elijas un respaldo.
- Portable: en la carpeta `CuotaDatos` junto al .exe (se reconoce por el nombre del .exe o porque ya existe esa carpeta).
- Fotos: carpeta `Estudio` junto a los datos, cada una con su miniatura (`-mini.jpg`). La interfaz las reduce a 1600 px antes de guardarlas y las muestra con `foto://` (`ui/js/fotos.js`).
- El archivo usa el mismo formato que la app de iPhone. Lo que solo existe en la PC (clientes, consumibles, ventas, presupuestos, tutoriales, portafolio; etapa, estilo y fotos de cada pedido en `pcPhotos`) va en la llave `pc` o se conserva al recibir el pedido del iPhone, que lo ignora.

## Actualizaciones

- La app busca versiones nuevas de PC en GitHub al abrir y cada 6 horas (Configuración › Actualizaciones) y, si hay, ofrece **Actualizar ahora**.
- Cada versión publica `cuota-pc-actualizacion.json`, la app completa comprimida (`Cuota-PC-completa-X.zst`) y parches con solo lo que cambió desde las 3 versiones anteriores (`Cuota-PC-parche-A-a-X.zst`). La app baja el parche de su versión; si su .exe no coincide con el publicado, baja la completa comprimida.
- El .exe nuevo se arma junto al actual, se compara con la huella publicada y se cambia por el actual (el actual queda como `.anterior`). La app se reabre sola y borra el `.anterior`. Funciona igual en la versión instalada y en la portable (la portable conserva su nombre y su carpeta `CuotaDatos`).
- Novedades: `ui/js/novedades.js`. Al publicar algo nuevo, agrega arriba una entrada con `version: '__VERSION__'` y pon el número real en la que antes lo tenía. Se muestran al abrir después de actualizar y en Configuración › Novedades.
- `desktop/tools/preparar-actualizacion.mjs` arma esos archivos en la compilación y, en Windows, prueba que la app se reemplace y se reabra (y que se actualice con parche desde la versión anterior, si ya tenía esta función) antes de publicar.

## Compilar

GitHub Actions compila en cada push a la rama `pc` (`.github/workflows/build-windows.yml`) y publica una versión de prueba `pc-vX` que nunca se marca como la más reciente, para no afectar la fuente de SideStore y AltStore. Las ramas `pc-prueba-*` compilan y prueban lo mismo sin publicar nada.

Peso: HTTPS con el propio Windows (Schannel) en lugar de rustls, zstd sin formatos viejos (`thin`), `opt-level = "z"` y el inicio con Windows escrito directo en el registro, sin complemento.

En una PC con Rust y Node: `cd desktop && npx @tauri-apps/cli@2 build`.

Pruebas de la lógica: `node desktop/tests/core.test.mjs`.
