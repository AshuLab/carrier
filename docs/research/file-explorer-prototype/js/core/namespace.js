/* Capas, igual que en la app (macos/AGENTS.md): core = lógica pura sin vista · ui = piezas generales ·
   platform = adaptadores (acá, un sistema de archivos falso) · features = composición de una pantalla.
   Una capa solo mira hacia abajo: ui no nombra features, core no nombra ui. */
window.Carrier = { core:{}, ui:{}, platform:{}, features:{} };
