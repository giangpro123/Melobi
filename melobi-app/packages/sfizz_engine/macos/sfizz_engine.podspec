Pod::Spec.new do |s|
  s.name             = 'sfizz_engine'
  s.version          = '0.1.0'
  s.summary          = 'Plays SFZ instruments with the sfizz engine.'
  s.description      = 'sfizz and a small audio output layer, prebuilt by tool/build_native.sh host.'
  s.homepage         = 'https://github.com/sfztools/sfizz'
  s.license          = { :file => '../LICENSE' }
  s.author           = 'Melobi'
  s.source           = { :path => '.' }
  # Prebuilt dylib: CocoaPods copies it into Melobi.app/Contents/Frameworks.
  s.vendored_libraries = 'libsfizz_engine.dylib'
  s.dependency 'FlutterMacOS'
  s.platform = :osx, '12.0'
end
