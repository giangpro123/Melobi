Pod::Spec.new do |s|
  s.name             = 'sfizz_engine'
  s.version          = '0.1.0'
  s.summary          = 'Plays SFZ instruments with the sfizz engine.'
  s.description      = 'sfizz and a small audio output layer, prebuilt by tool/build_native.sh.'
  s.homepage         = 'https://github.com/sfztools/sfizz'
  s.license          = { :file => '../LICENSE' }
  s.author           = 'Melobi'
  s.source           = { :path => '.' }
  s.vendored_frameworks = 'sfizz_engine/Frameworks/sfizz_engine.xcframework'
  s.dependency 'Flutter'
  s.platform = :ios, '15.0'
end
