#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
#
Pod::Spec.new do |s|
  s.name             = 'local_biometrics_manager'
  s.version          = '0.1.0'
  s.summary          = 'Advanced biometric authentication for Flutter.'
  s.description      = <<-DESC
Fingerprint / Face ID / passcode authentication with custom prompts, lockout
monitoring and a live status stream.
                       DESC
  s.homepage         = 'https://github.com/example/local_biometrics_manager'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Example' => 'dev@example.com' }
  s.source           = { :path => '.' }
  # Point CocoaPods at the same sources the Swift Package uses, so the plugin
  # supports both CocoaPods and Swift Package Manager from one set of files.
  s.source_files     = 'local_biometrics_manager/Sources/local_biometrics_manager/**/*.swift'
  s.dependency 'Flutter'
  s.platform         = :ios, '12.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'
end
