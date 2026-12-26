#import <Foundation/Foundation.h>
#import <Capacitor/Capacitor.h>

// Register plugin methods so Capacitor can route JS calls to the Swift implementation.
// Method names MUST match the Swift @objc func names and the Android @PluginMethod names.
CAP_PLUGIN(GpsPlugin, "GpsPlugin",
    CAP_PLUGIN_METHOD(start, CAPPluginReturnPromise);
    CAP_PLUGIN_METHOD(stop,  CAPPluginReturnPromise);
)
