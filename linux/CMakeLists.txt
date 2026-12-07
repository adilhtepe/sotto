cmake_minimum_required(VERSION 3.13)
project(sotto_linux C CXX)
# The SDK (../sdk): library and the vban_* tools the tests use
set(VBAN_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(VBAN_BUILD_BENCH OFF CACHE BOOL "" FORCE)
add_subdirectory(../sdk sdk)

# sotto-pw: "Sotto in" / "Sotto out" virtual devices on PipeWire
# (built when libpipewire-0.3 development files are installed)
find_package(PkgConfig QUIET)
if(PKG_CONFIG_FOUND)
    pkg_check_modules(PIPEWIRE QUIET IMPORTED_TARGET libpipewire-0.3)
endif()
if(PIPEWIRE_FOUND)
    add_executable(sotto-pw pipewire/sotto_pw.c)
    target_link_libraries(sotto-pw PRIVATE vban PkgConfig::PIPEWIRE)
    target_compile_options(sotto-pw PRIVATE -Wall -Wextra)
    install(TARGETS sotto-pw RUNTIME DESTINATION bin)
else()
    message(STATUS "libpipewire-0.3 not found: sotto-pw is not built")
endif()
# The kernel module (kernel/) builds with the kernel's own build system: make -C kernel
