// Novedades de Cuota para PC, de la más nueva a la más vieja.
//
// Al publicar una versión, agrega arriba una entrada con version: '__VERSION__'
// y cambia el '__VERSION__' de la entrada anterior por su número real.
// La compilación pone el número de versión en lugar de '__VERSION__' y copia
// estos cambios a la información de la actualización que se descarga.
export const NOVEDADES = [
  {
    version: '__VERSION__',
    cambios: [
      'Fotos de referencia en cada pedido: agrégalas con el botón, arrastrándolas desde una carpeta o con Ctrl+V, y ábrelas en grande o en el visor de Windows mientras dibujas.',
      'Portafolio nuevo en Estudio: tus dibujos y tatuajes terminados con fotos, estilo y etiquetas, destacados y un modo Presentar para enseñarlos a tus clientes.',
      'Los 9 estilos del iPhone para ver tus gastos: Baraja, Cartera, Lista, Compacta, Cuadrícula, Barras, Mosaico, Línea de tiempo y Mazo. Se elige en Gastos o en Configuración y se recuerda.',
      'Clic derecho en un gasto: marcar como pagado, deshacer el último pago, pausar, cancelar, cuánto lo usas, duplicar o eliminar.',
      'Como en el iPhone: catálogo de más de 100 servicios al agregar, registrar ajustes para gastar menos, cambios de precio, total pagado, recordar a quien comparte contigo por WhatsApp y dividir en partes iguales.',
      'Estadísticas de gastos: presupuesto mensual, gasto por método de pago, los 5 más caros y los que subieron de precio. Exporta tus cobros al calendario (.ics).',
      'Avisos: fin de las pruebas gratis, los vencidos se recuerdan cada día y un resumen de la semana los lunes. Al iniciar con Windows, Cuota abre minimizada.',
      'Respaldos más seguros: la copia del día guarda cómo estaban tus datos antes del primer cambio, puedes restaurar cualquiera desde Configuración y, si el archivo se daña, ya no se reemplaza por uno vacío.',
      'La app pesa cerca de un 30 % menos y las tarjetas de colores claros ahora se leen con texto oscuro.',
    ],
  },
  {
    version: '1.0.5',
    cambios: [
      'Sincronización con el iPhone: vincúlalo una vez con el código QR y cada gasto, pago, dibujo o tatuaje que agregues, cambies o borres en uno aparece solo en el otro.',
      'Funciona mientras Cuota está abierta en la PC y los dos están en el mismo Wi-Fi. Si cambias lo mismo en los dos, se queda el cambio más reciente.',
      'Necesitas Cuota 1.1.23 o más nueva en el iPhone.',
    ],
  },
  {
    version: '1.0.4',
    cambios: [
      'Primera actualización que llega dentro de la app: solo se descargaron los cambios desde la 1.0.3.',
      'La compilación ahora prueba en Windows la descarga desde GitHub y la actualización con parche antes de publicar.',
    ],
  },
  {
    version: '1.0.3',
    cambios: [
      'Cuota se actualiza sola: busca versiones nuevas, descarga solo lo que cambió, se instala encima, se cierra y vuelve a abrir ya actualizada.',
      'Al abrir después de actualizar verás lo nuevo, y en Configuración › Novedades puedes volver a leerlo.',
      'Después de actualizar se borra la versión anterior y lo que haya sobrado de la descarga.',
    ],
  },
  {
    version: '1.0.2',
    cambios: [
      'Conectar con el iPhone por código QR: tus gastos, pagos y pedidos pendientes llegan por la misma red Wi-Fi.',
    ],
  },
  {
    version: '1.0.1',
    cambios: [
      'Primera versión para Windows: Gastos, Presupuestos, Calendario, Estadísticas, Ahorro, Pedidos, Clientes, Cobros, Consumibles, Costos y ganancias y Tutoriales.',
    ],
  },
];

const num = v => String(v).split('.').map(n => parseInt(n) || 0);
export function newer(a, b) {
  const x = num(a), y = num(b);
  for (let i = 0; i < Math.max(x.length, y.length); i++) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) > (y[i] || 0);
  return false;
}
/// La versión que corre: en la app compilada la primera entrada ya trae su número.
export function current(version) {
  return NOVEDADES[0].version === '__VERSION__' ? { ...NOVEDADES[0], version } : NOVEDADES[0];
}
/// Lo nuevo desde `seen` hasta `version` (incluida).
export function since(seen, version) {
  const list = [current(version), ...NOVEDADES.slice(1)];
  return list.filter(n => newer(n.version, seen || '0') && !newer(n.version, version));
}
