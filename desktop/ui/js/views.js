// Registro de pantallas y acciones.
import { personalViews, personalActions, personalChange } from './v_personal.js';
import { studioViews, studioActions, studioChange } from './v_studio.js';
import { portfolioViews, portfolioActions, portfolioChange } from './v_portafolio.js';
import { photoActions } from './fotos.js';

export const NAV = [
  { id: 'gastos', g: 'p', label: 'Gastos', d: 'M3 7h18v12H3z M3 7l3-3h12l3 3 M16 13h2' },
  { id: 'presupuestos', g: 'p', label: 'Presupuestos', d: 'M12 3v9h9 M21 12a9 9 0 1 1-9-9' },
  { id: 'calendario', g: 'p', label: 'Calendario', d: 'M4 5h16v15H4z M4 10h16 M9 3v4 M15 3v4' },
  { id: 'estadisticas', g: 'p', label: 'Estadísticas', d: 'M4 20V10 M10 20V4 M16 20v-7 M22 20H2' },
  { id: 'ahorro', g: 'p', label: 'Ahorro', d: 'M3 7h18v10H3z M14.5 12a2.5 2.5 0 1 1-5 0 2.5 2.5 0 0 1 5 0z' },
  { id: 'pedidos', g: 'e', label: 'Pedidos y citas', d: 'M14 4l6 6-9 9H5v-6z' },
  { id: 'clientes', g: 'e', label: 'Clientes', d: 'M9 11a4 4 0 1 0 0-8 4 4 0 0 0 0 8z M2 21c0-4 3-6 7-6s7 2 7 6 M17 5a3 3 0 0 1 0 6 M22 21c0-3-2-5-5-5' },
  { id: 'cobros', g: 'e', label: 'Cobros', d: 'M12 2v20 M17 6H9.5a3.5 3.5 0 0 0 0 7h5a3.5 3.5 0 0 1 0 7H6' },
  { id: 'consumibles', g: 'e', label: 'Consumibles', d: 'M3 7l9-4 9 4v10l-9 4-9-4z M3 7l9 4 9-4 M12 11v10' },
  { id: 'ganancias', g: 'e', label: 'Costos y ganancias', d: 'M3 17l6-6 4 4 8-8 M15 7h6v6' },
  { id: 'portafolio', g: 'e', label: 'Portafolio', d: 'M4 5h16v14H4z M4 15l4.5-4.5 4 4 3-3 4.5 4.5 M15 9.5h.01' },
  { id: 'tutoriales', g: 'e', label: 'Tutoriales', d: 'M4 4h11a3 3 0 0 1 3 3v13H7a3 3 0 0 1-3-3z M10 9l4 2.5-4 2.5z' },
  { id: 'configuracion', g: 'c', label: 'Configuración', d: 'M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z M12 2v3 M12 19v3 M2 12h3 M19 12h3 M5 5l2 2 M17 17l2 2 M5 19l2-2 M17 7l2-2' },
];
export const VIEWS = { ...personalViews, ...studioViews, ...portfolioViews };
export const ACTIONS = { ...personalActions, ...studioActions, ...portfolioActions, ...photoActions };
export const CHANGES = { ...personalChange, ...studioChange, ...portfolioChange };
