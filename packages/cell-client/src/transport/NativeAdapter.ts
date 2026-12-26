import type { ICellClient } from './ICellClient';
import { CellPlugin } from 'capacitor-plugin-cell';

/**
 * NativeAdapter routes communication through the Capacitor plugin layer 
 * to the C++ Cell Kernel via JNI (Android) or C Interop (iOS).
 * 
 * This class implements ICellClient and handles all transport serialization/deserialization,
 * enforcing the Protobuf Base64 format that the backend expects.
 */
export class NativeAdapter implements ICellClient {
    private handlers: ((name: string, obj: object) => void)[] = [];
    private _connected = false;

    constructor() {
        // Register the single upstream listener from C++ Kernel callbacks
        CellPlugin.addListener('packetIn', (event: { name: string; payload: string }) => {
            try {
                const webClient = (window as any).WsClient || (window as any).CellClient;
                if (!webClient || !webClient.WebEventProto || !webClient.proto_root_) {
                    console.warn('[NativeAdapter] Cannot receive packetIn: Missing WsClient or WebEventProto/ProtoRoot.');
                    return;
                }

                // 1. Decode Base64 from C++ Kernel callback (payload is the base64 string)
                const bytes = Uint8Array.from(atob(event.payload), c => c.charCodeAt(0));

                // 2. Decode outer WebEvent wrapper
                const webEvent = webClient.WebEventProto.decode(bytes);
                if (!webEvent || !webEvent.name) {
                    throw new Error("Failed to decode external WebEvent container (missing name).");
                }

                // 3. Lookup and decode inner payload using the service proto_root_
                // Note: webEvent.payload may be empty (e.g. Generic.Client.ConfigComplete has no fields)
                const lookupType = webClient.proto_root_.lookupType(webEvent.name);
                if (!lookupType) {
                    throw new Error(`Unknown event type provided by kernel: ${webEvent.name}`);
                }

                let internalObject: object;
                try {
                    // webEvent.payload may be null or empty for zero-field messages
                    // (e.g. Generic.Client.ConfigComplete has no proto fields).
                    // protobufjs returns null for a missing `bytes` field in proto3,
                    // so we must fall back to an empty Uint8Array to avoid a TypeError.
                    const innerBytes = (webEvent.payload && (webEvent.payload as Uint8Array).length > 0)
                        ? webEvent.payload as Uint8Array
                        : new Uint8Array(0);
                    internalObject = lookupType.decode(innerBytes);
                } catch (e) {
                    console.error(`[NativeAdapter] Failed to decode inner Protobuf payload for event ${webEvent.name}.`, e);
                    // In case of internal decoding error, fall back gracefully 
                    throw new Error("Internal Protobuf decoding failure.");
                }

                // 4. Dispatch the successfully decoded object (Primary handler)
                this.handlers.forEach((h) => {
                    try {
                        h(webEvent.name, internalObject);
                    } catch (vueErr) {
                        console.error(`[NativeAdapter] Error in primary Vue handler for event ${webEvent.name}:`, vueErr);
                    }
                });

                // 5. 同步轉發給舊版 Protocol.js 的 onPacketIn，觸發 GenericMessageHandler 處理 Web.AddProto
                if (webClient && Array.isArray(webClient.onPacketIn)) {
                    console.log("[NativeAdapter] Forwarding event to legacy onPacketIn handlers for backward compatibility.");
                    webClient.onPacketIn.forEach((legacyHandler: any) => {
                        try {
                            legacyHandler(webEvent.name, internalObject);
                        } catch (e) {
                            console.error("[NativeAdapter] Error in legacy handler during event forwarding:", e);
                        }
                    });
                }

                // 6. Cache the full protobuf root after every Web.AddProto. The reused kernel
                // (hot restart while the process survives) does NOT re-push Web.AddProto, so the
                // app must rebuild the proto root from cache to keep PacketOut/packetIn working.
                if (webEvent.name === 'Web.AddProto') {
                    try {
                        localStorage.setItem('proto_cache', JSON.stringify(webClient.proto_root_.toJSON()));
                    } catch (e) {
                        console.warn("[NativeAdapter] Failed to cache proto root", e);
                    }
                }

            } catch (e) {
                console.error(`[NativeAdapter] Failed to process incoming packetIn from kernel. Reason: ${(e as Error).message}`, e);
            }
        });
    }

    /**
     * Recursively injects camelCase aliases for snake_case keys so protobufjs
     * field lookup (which uses camelCase properties) matches the payload.
     * Mirrors the ensureCamelCase helper in Protocol.js used by the PC adapter.
     */
    private static ensureCamelCase(obj: any): any {
        if (obj === null || typeof obj !== 'object') return obj;
        if (obj instanceof Uint8Array || obj instanceof ArrayBuffer || obj instanceof Date) return obj;
        if (Array.isArray(obj)) return obj.map((v) => NativeAdapter.ensureCamelCase(v));
        const newObj: any = {};
        for (const key of Object.keys(obj)) {
            const camelKey = key.replace(/_([a-z])/g, (g: string) => g[1].toUpperCase());
            const val = NativeAdapter.ensureCamelCase(obj[key]);
            newObj[camelKey] = val;
            if (camelKey !== key) newObj[key] = val;
        }
        return newObj;
    }

    /**
     * Converts a Uint8Array to a Base64 string. Chunked to avoid the V8
     * Function.prototype.apply argument-count limit (approx 65k) on large
     * payloads such as voiceprint audio buffers.
     */
    private static bytesToBase64(bytes: Uint8Array): string {
        let binary = '';
        const CHUNK = 0x8000;
        for (let i = 0; i < bytes.length; i += CHUNK) {
            binary += String.fromCharCode.apply(null, Array.from(bytes.subarray(i, i + CHUNK)));
        }
        return btoa(binary);
    }

    /**
     * Sends an event payload by encoding the JSON data as ProtoBuf Base64.
     * @param eventName The fully qualified name of the event (e.g., 'Generic.Client.Clicked').
     * @param payload The JavaScript object/data associated with the event.
     */
    PacketOut(eventName: string, payload: object): void {
        const wsClient = (window as any).WsClient || (window as any).CellClient;

        if (!wsClient || !wsClient.proto_root_) {
            console.error('[NativeAdapter] Cannot send packet out: WsClient or protoRoot_ not available.');
            return;
        }

        try {
            // 1. Lookup the required Protobuf Type from the service root
            const lookupType = wsClient.proto_root_.lookupType(eventName);
            if (!lookupType) {
                console.error(`[NativeAdapter] Cannot send packet: Unknown event type "${eventName}".`);
                return;
            }

            // 2. Encode the JavaScript object payload into binary format, and finalize the ArrayBuffer.
            const adaptedMsg = NativeAdapter.ensureCamelCase(payload);
            const encodedPayload = lookupType.encode(adaptedMsg).finish(); // <-- 關鍵修正點：使用 .finish()

            // 3. Convert Uint8Array from protobuf to Base64 string for reliable transit
            const base64 = NativeAdapter.bytesToBase64(encodedPayload);

            // 4. Send the final encapsulated packet structure
            CellPlugin.packetOut({ name: eventName, payload: base64 });
        } catch (e) {
            console.error('[NativeAdapter] Fatal error during PacketOut transmission.', e);
        }
    }

    addPacketInHandler(handler: (name: string, obj: object) => void): void {
        this.handlers.push(handler);
    }

    isConnected(): boolean {
        return this._connected;
    }

    connect(url?: string): void {
        // Use caller-provided SCXML entry path, falling back to a generic default.
        const path = url && url.endsWith('.scxml') ? url : 'scxml/app_service.scxml';
        CellPlugin.initialize({ path })
            .then((res: any) => {
                this._connected = true;
                const reused = !!(res && res.reused);
                console.log('[NativeAdapter] Kernel initialized' + (reused ? ' (reused existing instance)' : '') + ' with path: ' + path);
                if (reused) {
                    // The kernel is a process-wide singleton and keeps running. No Layout will be
                    // re-pushed, so the app must restore the UI from its last cached snapshot.
                    window.dispatchEvent(new CustomEvent('cell:reused', { detail: true }));
                }
            })
            .catch((err: any) => {
                console.error(`[NativeAdapter] Kernel initialization failed`, err);
            });
    }

    disconnect(): void {
        CellPlugin.destroy().then(() => {
            this._connected = false;
            console.log('[NativeAdapter] Kernel destroyed.');
        });
    }
}
