import { WebPlugin } from '@capacitor/core';

import type { CapacitorPluginPlugin, SpeechRecognizeOptions, SpeechRecognizeResult, StartRecordingResult, StopRecordingResult } from './definitions';

export class CapacitorPluginWeb extends WebPlugin implements CapacitorPluginPlugin {
  async initialize(_options: { path?: string }): Promise<void> {
    console.warn('Cell Core is not supported on web platform directly.');
  }

  async packetOut(_options: { name: string; payload: string }): Promise<void> {
    console.warn('Cell Core is not supported on web platform directly.');
  }

  async destroy(): Promise<void> {
    console.warn('Cell Core is not supported on web platform directly.');
  }

  async startForegroundService(): Promise<void> {
    console.warn('ForegroundService is only supported on native platform.');
  }

  async stopForegroundService(): Promise<void> {
    console.warn('ForegroundService is only supported on native platform.');
  }

  async startRecording(): Promise<StartRecordingResult> {
    console.warn('startRecording is not supported on web platform.');
    return {};
  }

  async stopRecording(): Promise<StopRecordingResult> {
    console.warn('stopRecording is not supported on web platform.');
    return { audioData: [] };
  }

  async requestMicPermission(): Promise<{ granted: boolean }> {
    console.warn('requestMicPermission is not supported on web platform.');
    return { granted: true };
  }

  async speechRecognize(_options: SpeechRecognizeOptions): Promise<SpeechRecognizeResult> {
    console.warn('speechRecognize is not supported on web platform.');
    return { text: '' };
  }
}
