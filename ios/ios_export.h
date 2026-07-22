#import <Flutter/Flutter.h>

// Umbrella header for the local_biometrics_manager iOS plugin.
//
// The actual implementation lives in Classes/LocalBiometricsManagerPlugin.swift.
// This header exists so the plugin class is discoverable from Objective-C
// (Flutter's generated registrant is Objective-C) and so CocoaPods has a public
// header to export. The Swift class is annotated `@objc` and inherits from
// NSObject, so no additional bridging is required here.
@interface LocalBiometricsManagerPluginProxy : NSObject
@end
