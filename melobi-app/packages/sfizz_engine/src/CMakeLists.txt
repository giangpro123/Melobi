# Builds one self-contained library: our C interface + sfizz + audio output.
# Run tool/build_native.sh rather than calling this directly.
cmake_minimum_required(VERSION 3.19)
project(sfizz_engine LANGUAGES C CXX)

set(SFIZZ_SOURCE_DIR "" CACHE PATH "Checkout of sfztools/sfizz")
if(NOT EXISTS "${SFIZZ_SOURCE_DIR}/src/sfizz.h")
  message(FATAL_ERROR "Set SFIZZ_SOURCE_DIR to a sfizz checkout")
endif()
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

add_subdirectory("${SFIZZ_SOURCE_DIR}" sfizz EXCLUDE_FROM_ALL)

add_library(sfizz_engine SHARED sfizz_engine.cpp miniaudio_impl.c)
target_link_libraries(sfizz_engine PRIVATE sfizz::static)
set_target_properties(sfizz_engine PROPERTIES
  C_VISIBILITY_PRESET hidden CXX_VISIBILITY_PRESET hidden
  VISIBILITY_INLINES_HIDDEN ON)

if(APPLE)
  set_source_files_properties(miniaudio_impl.c PROPERTIES
    COMPILE_OPTIONS "-x;objective-c;-fobjc-arc")
  target_link_options(sfizz_engine PRIVATE -Wl,-exported_symbol,_sfe_*)
  target_link_libraries(sfizz_engine PRIVATE
    "-framework Foundation" "-framework CoreFoundation"
    "-framework AudioToolbox" "-framework CoreAudio")
  if(IOS)
    target_link_libraries(sfizz_engine PRIVATE "-framework AVFoundation")
    set_target_properties(sfizz_engine PROPERTIES
      FRAMEWORK TRUE
      MACOSX_FRAMEWORK_IDENTIFIER com.melobi.sfizz-engine
      MACOSX_FRAMEWORK_SHORT_VERSION_STRING 0.1.0
      MACOSX_FRAMEWORK_BUNDLE_VERSION 1
      XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED NO)
  endif()
elseif(ANDROID)
  target_link_options(sfizz_engine PRIVATE
    -Wl,--exclude-libs,ALL -Wl,-z,max-page-size=16384)
  target_link_libraries(sfizz_engine PRIVATE log)
endif()
