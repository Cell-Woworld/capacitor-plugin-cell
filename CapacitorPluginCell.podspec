require 'json'

package = JSON.parse(File.read(File.join(__dir__, 'package.json')))

# Dynamic scanning of all .a libraries to force_load them
libs = Dir.glob(File.join(__dir__, 'ios/lib/*.a')).map do |lib_path|
  lib_name = File.basename(lib_path)
  "-force_load \"${PODS_TARGET_SRCROOT}/ios/lib/#{lib_name}\""
end.compact

Pod::Spec.new do |s|
  s.name = 'CapacitorPluginCell'
  s.version = package['version']
  s.summary = package['description']
  s.license = package['license']
  s.homepage = package['repository']['url']
  s.author = package['author']
  s.source = { :git => package['repository']['url'], :tag => s.version.to_s }
  s.source_files = 'ios/Sources/**/*.{swift,h,m,c,cc,mm,cpp}'
  s.vendored_libraries = 'ios/lib/*.a'
  s.preserve_paths = 'ios/inc/**/*', 'ios/lib/*.a'
  s.pod_target_xcconfig = { 
    'HEADER_SEARCH_PATHS' => '"${PODS_TARGET_SRCROOT}/ios/inc"',
    'OTHER_LDFLAGS' => libs.join(' ')
  }
  s.ios.deployment_target = '15.0'
  s.dependency 'Capacitor'
  s.dependency 'ZIPFoundation', '~> 0.9'
  s.swift_version = '5.1'
end
