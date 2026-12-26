#import <Foundation/Foundation.h>
#import <Capacitor/Capacitor.h>

// Register plugin methods so Capacitor can route JS calls to the Swift implementation.
// Method names MUST match the Swift @objc func names and the Android @PluginMethod names.
CAP_PLUGIN(P2PBackground, "P2PBackground",
    CAP_PLUGIN_METHOD(setDriverMode, CAPPluginReturnPromise);
    CAP_PLUGIN_METHOD(isDriverMode,  CAPPluginReturnPromise);
    CAP_PLUGIN_METHOD(getDeviceId,   CAPPluginReturnPromise);
)
