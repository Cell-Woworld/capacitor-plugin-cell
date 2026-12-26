import type { ICellClient } from './ICellClient';

/**
 * WsAdapter wraps window.WsClient for development and PC production environments.
 */
export class WsAdapter implements ICellClient {
  PacketOut(eventName: string, payload: object): void {
    (window as any).WsClient.PacketOut(eventName, payload);
  }

  addPacketInHandler(handler: (name: string, obj: object) => void): void {
    (window as any).WsClient.addPacketInHandler(handler);
  }

  isConnected(): boolean {
    const ws = (window as any).WsClient;
    return ws?.socket != null && ws.socket.readyState === WebSocket.OPEN;
  }

  connect(url?: string): void {
    const target = url ?? (import.meta as any).env?.VITE_KERNEL_WS_URL ?? 'localhost:8888';
    (window as any).WsClient.connectSocket(target);
  }

  disconnect(): void {
    const ws = (window as any).WsClient;
    ws?.socket?.close();
    if (ws) ws.socket = null;
  }
}
