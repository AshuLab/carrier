import { useState, useSyncExternalStore } from 'react';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';

const [LEAST, MOST, PAGE, STEP] = [280, 800, 560, 16];
export const sidebarWidth = (wanted: number) => Math.round(Math.max(LEAST, Math.min(wanted, MOST, innerWidth - PAGE)));

/** The edge of the sidebar, dragged or moved with the arrows; the page keeps the room it needs. */
export function SidebarResizer({ preferences }: { preferences: PreferencesStore }) {
  const { 'sidebar.width': width } = useSyncExternalStore(preferences.subscribe, preferences.state);
  const [isDragging, setDragging] = useState(false);
  const resize = (to: number) => preferences.set('sidebar.width', sidebarWidth(to));
  return (
    <div
      role="separator"
      aria-orientation="vertical"
      aria-label="Sidebar width"
      aria-valuenow={width}
      aria-valuemin={LEAST}
      aria-valuemax={MOST}
      tabIndex={0}
      data-dragging={isDragging || undefined}
      className="absolute inset-y-0 -right-1 z-20 hidden w-2 cursor-col-resize touch-none outline-none after:absolute after:inset-y-0 after:left-1/2 after:w-0.5 hover:after:bg-sidebar-border focus-visible:after:bg-ring data-dragging:after:bg-ring md:block"
      onPointerDown={(event) => {
        event.currentTarget.setPointerCapture(event.pointerId);
        setDragging(true);
      }}
      onPointerMove={(event) => isDragging && resize(event.clientX)}
      onLostPointerCapture={() => setDragging(false)}
      onDoubleClick={() => preferences.set('sidebar.width', undefined)}
      onKeyDown={({ key }) => (key === 'ArrowLeft' || key === 'ArrowRight') && resize(width + (key === 'ArrowLeft' ? -STEP : STEP))}
    />
  );
}
