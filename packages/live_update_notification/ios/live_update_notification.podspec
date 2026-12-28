#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint live_update_notification.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'live_update_notification'
  s.version          = '0.9.0'
  s.summary          = 'iOS Live Activities and Android Live Update notifications with one Dart API.'
  s.description      = <<-DESC
iOS Live Activities and Android Live Update notifications with one Dart API.
                       DESC
  s.homepage         = 'https://github.com/cyclone-pk/live_update_notification'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Zakria Khan' => 'https://github.com/cyclone-pk', 'Teruaki Kinoshita' => 'https://github.com/metal-president' }
  s.source           = { :path => '.' }
  s.source_files = 'live_update_notification/Sources/live_update_notification/**/*.swift', 'live_update_notification/Sources/live_update_notification_objc/**/*.{h,m}'
  s.public_header_files = 'live_update_notification/Sources/live_update_notification_objc/include/*.h'
  s.requires_arc = true
  s.resource_bundles = { 'live_update_notification_privacy' => ['live_update_notification/Sources/live_update_notification/PrivacyInfo.xcprivacy'] }
  s.dependency 'Flutter'
  s.platform = :ios, '15.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.9'

end
