#import <Foundation/Foundation.h>
#import <Capacitor/Capacitor.h>

// Register plugin methods so Capacitor can route JS calls to the Swift implementation.
// Method names MUST match the Swift @objc func names and the Android @PluginMethod names.
CAP_PLUGIN(CapacitorPluginPlugin, "CapacitorPlugin",
    CAP_PLUGIN_METHOD(initialize,       CAPPluginReturnPromise);
    CAP_PLUGIN_METHOD(destroy,          CAPPluginReturnPromise);
    CAP_PLUGIN_METHOD(packetOut,        CAPPluginReturnPromise);
    CAP_PLUGIN_METHOD(startForegroundService, CAPPluginReturnPromise);
    CAP_PLUGIN_METHOD(stopForegroundService,  CAPPluginReturnPromise);
    CAP_PLUGIN_METHOD(startRecording,   CAPPluginReturnPromise);
    CAP_PLUGIN_METHOD(stopRecording,    CAPPluginReturnPromise);
    CAP_PLUGIN_METHOD(speechRecognize,  CAPPluginReturnPromise);
    CAP_PLUGIN_METHOD(requestMicPermission, CAPPluginReturnPromise);
)
