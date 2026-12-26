import { Capacitor } from '@capacitor/core';
import { WsAdapter } from './WsAdapter';
import { NativeAdapter } from './NativeAdapter';
import type { ICellClient } from './ICellClient';

/**
 * Factory function: creates the appropriate CellClient adapter
 * based on the current runtime environment.
 *
 *   Capacitor.isNativePlatform() === true  → NativeAdapter (Android/iOS)
 *   Capacitor.isNativePlatform() === false → WsAdapter     (browser/dev)
 *   VITE_FORCE_WS_ADAPTER === 'true'       → WsAdapter     (override for debug)
 */
export function createCellClient(): ICellClient {
  const forceWs = (import.meta as any).env?.VITE_FORCE_WS_ADAPTER === 'true';

  if (!forceWs && Capacitor.isNativePlatform()) {
    console.log(`[CellClient] Platform: ${Capacitor.getPlatform()} → NativeAdapter`);
    return new NativeAdapter();
  } else {
    console.log('[CellClient] Platform: web → WsAdapter');
    return new WsAdapter();
  }
}

export type { ICellClient };
export { WsAdapter, NativeAdapter };
