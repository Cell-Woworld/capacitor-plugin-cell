import type { PluginListenerHandle } from '@capacitor/core';

export interface PacketInEvent {
  name: string;
  payload: string; // Base64 encoded protobuf payload
}

export interface SpeechRecognizeOptions {
  /** BCP 47 language tag, e.g. 'zh-TW', 'en-US' */
  lang: string;
  /** Maximum duration in ms (default 4000) */
  durationMs?: number;
  speakDurationMs?: number;
}

export interface SpeechRecognizeResult {
  /** Transcribed text from speech recognition */
  text: string;
}

export interface StartRecordingResult {}

export interface StopRecordingResult {
  /** Captured PCM float samples (16kHz mono) */
  audioData: number[];
}

export interface CapacitorPluginPlugin {
  initialize(options: { path?: string }): Promise<void>;
  packetOut(options: { name: string; payload: string }): Promise<void>;
  destroy(): Promise<void>;
  startForegroundService(): Promise<void>;
  stopForegroundService(): Promise<void>;
  startRecording(): Promise<StartRecordingResult>;
  stopRecording(): Promise<StopRecordingResult>;
  requestMicPermission(): Promise<{ granted: boolean }>;
  speechRecognize(options: SpeechRecognizeOptions): Promise<SpeechRecognizeResult>;

  addListener(
    eventName: 'packetIn',
    listenerFunc: (event: PacketInEvent) => void,
  ): Promise<PluginListenerHandle>;
}
