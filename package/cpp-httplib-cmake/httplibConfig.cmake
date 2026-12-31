# CMake package for Buildroot's meson-built cpp-httplib (header only).
# Installed by tezuka_fw package/cpp-httplib-cmake; see cpp-httplib-cmake.mk.

include(CMakeFindDependencyMacro)
find_dependency(OpenSSL)
find_dependency(ZLIB)

if(NOT TARGET httplib::httplib)
  get_filename_component(_httplib_prefix "${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)

  foreach(_httplib_lib brotlicommon brotlidec brotlienc)
    find_library(httplib_${_httplib_lib}_LIBRARY NAMES ${_httplib_lib})
    if(NOT httplib_${_httplib_lib}_LIBRARY)
      set(httplib_FOUND FALSE)
      set(httplib_NOT_FOUND_MESSAGE "lib${_httplib_lib} not found")
      return()
    endif()
  endforeach()

  add_library(httplib::httplib INTERFACE IMPORTED)
  set_target_properties(httplib::httplib PROPERTIES
    INTERFACE_INCLUDE_DIRECTORIES "${_httplib_prefix}/include"
    INTERFACE_LINK_LIBRARIES "OpenSSL::SSL;OpenSSL::Crypto;ZLIB::ZLIB;${httplib_brotlicommon_LIBRARY};${httplib_brotlidec_LIBRARY};${httplib_brotlienc_LIBRARY}")
  unset(_httplib_prefix)
endif()
