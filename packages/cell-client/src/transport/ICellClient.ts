/**
 * Unified transport interface between the UI layer and Cell Kernel.
 * All UI code must depend solely on this interface.
 */
export interface ICellClient {
  /**
   * Send a named event with JSON payload to the Cell Kernel.
   * Serialization to the underlying format is handled by the adapter internally.
   */
  PacketOut(eventName: string, payload: object): void;

  /**
   * Register a handler for incoming events from the Cell Kernel.
   */
  addPacketInHandler(handler: (name: string, obj: object) => void): void;

  /** Query whether the transport channel is currently active. */
  isConnected(): boolean;

  /**
   * Initiate the transport connection.
   * @param url - For WsAdapter: WebSocket server URL. For NativeAdapter: ignored.
   */
  connect(url?: string): void;

  /** Tear down the transport connection and release resources. */
  disconnect(): void;
}
