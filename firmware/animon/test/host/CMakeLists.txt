# SPDX-License-Identifier: Apache-2.0
# Host-side tests for the firmware simulation (no ESP-IDF required).
# CI uses run_tests.sh (plain gcc); this file is the CMake equivalent for
# local IDE workflows: cmake -S . -B build && cmake --build build && ctest.

cmake_minimum_required(VERSION 3.16)
project(animon_firmware_host_tests C)

set(SIM_DIR ${CMAKE_CURRENT_SOURCE_DIR}/../../main/src/services/simulation)

add_executable(test_golden_vectors
    test_golden_vectors.c
    ${SIM_DIR}/pet_state.c
    ${SIM_DIR}/sim_config.c)

target_include_directories(test_golden_vectors PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/stub
    ${CMAKE_CURRENT_SOURCE_DIR}/../../main/src)

# FMA contraction would break bit-exactness with the Dart-generated vectors.
target_compile_options(test_golden_vectors PRIVATE -ffp-contract=off)
target_link_libraries(test_golden_vectors m)

enable_testing()
set(VECTORS_DIR ${CMAKE_CURRENT_SOURCE_DIR}/../../../examples/test_vectors)
add_test(NAME golden_vectors
    COMMAND test_golden_vectors
        ${VECTORS_DIR}/seed_0001.txt
        ${VECTORS_DIR}/seed_0002.txt)