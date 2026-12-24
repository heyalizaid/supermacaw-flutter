Pod::Spec.new do |s|
  s.name = "supermacaw"
  s.version = "0.1.2"
  s.summary = "SuperMacaw partner attribution for Flutter."
  s.homepage = "https://github.com/heyalizaid/supermacaw-flutter"
  s.license = { :file => "../LICENSE" }
  s.author = "SuperMacaw"
  s.source = { :path => "." }
  s.source_files = "supermacaw/Sources/supermacaw/*.swift"
  s.resource_bundles = { "SuperMacawPrivacy" => ["supermacaw/Sources/supermacaw/PrivacyInfo.xcprivacy"] }
  s.dependency "Flutter"
  s.platform = :ios, "15.0"
  s.frameworks = "AppTrackingTransparency"
  s.swift_version = "5.0"
  s.pod_target_xcconfig = { "DEFINES_MODULE" => "YES" }
end
