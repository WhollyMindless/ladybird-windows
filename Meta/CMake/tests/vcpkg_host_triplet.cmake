# Run from a scratch build directory with the host's expected triplet, for example:
# cmake -DEXPECTED_TRIPLET=x64-windows -P /path/to/Meta/CMake/tests/vcpkg_host_triplet.cmake
cmake_minimum_required(VERSION 3.30)

if (NOT DEFINED EXPECTED_TRIPLET)
    message(FATAL_ERROR "Set EXPECTED_TRIPLET to the native release triplet")
endif()

get_filename_component(source_root "${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)
set(CMAKE_CURRENT_SOURCE_DIR "${source_root}")
set(VCPKG_OVERLAY_TRIPLETS "${source_root}/Meta/CMake/vcpkg/release-triplets" CACHE STRING "")
include("${source_root}/Meta/CMake/vcpkg/generate_vcpkg_toolchain_variables.cmake")

if (NOT VCPKG_TARGET_TRIPLET STREQUAL EXPECTED_TRIPLET OR NOT VCPKG_HOST_TRIPLET STREQUAL EXPECTED_TRIPLET)
    message(FATAL_ERROR "Expected ${EXPECTED_TRIPLET}; got target=${VCPKG_TARGET_TRIPLET}, host=${VCPKG_HOST_TRIPLET}")
endif()
message(STATUS "Native vcpkg triplet check passed: ${EXPECTED_TRIPLET}")
