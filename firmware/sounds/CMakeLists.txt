cmake_minimum_required(VERSION 3.13)

# Generated headers (shiftedWavData*.h) go into the build folder,
# on the include search path (see top-level CMakeLists.txt).
set(GENERATED_DIR ${CMAKE_BINARY_DIR}/generated)

set(SHIFTED_HEADERS
  ${GENERATED_DIR}/shiftedWavData.h
  ${GENERATED_DIR}/shiftedWavData1.h
  ${GENERATED_DIR}/shiftedWavData2.h
  ${GENERATED_DIR}/shiftedWavData3.h
  ${GENERATED_DIR}/shiftedWavData4.h
)
set(PCM_FILES
  ${CMAKE_CURRENT_SOURCE_DIR}/jingle5_8bit.pcm
  ${CMAKE_CURRENT_SOURCE_DIR}/1khz_8bit.pcm
  ${CMAKE_CURRENT_SOURCE_DIR}/500hz_8bit.pcm
  ${CMAKE_CURRENT_SOURCE_DIR}/step_8bit.pcm
  ${CMAKE_CURRENT_SOURCE_DIR}/2khz_8bit.pcm
)

# Host tool that generates the shiftedWavData*.h headers.
# It is compiled with a custom command that invokes gcc directly, so the
# Pico SDK's cross-compiler (arm-none-eabi-gcc) can never be picked up.
find_program(HOST_C_COMPILER NAMES gcc cc clang)

if(NOT HOST_C_COMPILER)
    MESSAGE(FATAL_ERROR "### No host C compiler (gcc/cc/clang) found - gen_shifted_wav can not be built! ###")
endif()

set(GEN_SHIFTED_WAV_EXECUTABLE ${CMAKE_CURRENT_BINARY_DIR}/gen_shifted_wav)

add_custom_command(
  OUTPUT ${GEN_SHIFTED_WAV_EXECUTABLE}
  COMMAND ${HOST_C_COMPILER} -O2 -Wall -o ${GEN_SHIFTED_WAV_EXECUTABLE} ${CMAKE_CURRENT_SOURCE_DIR}/../buildtools/gen_shifted_wav.c
  DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/../buildtools/gen_shifted_wav.c
  COMMENT "Building gen_shifted_wav (host tool, gcc)"
)

# Only re-run when a .pcm file or the tool changes (not on every build).
add_custom_command(
  OUTPUT ${SHIFTED_HEADERS}
  COMMAND ${CMAKE_COMMAND} -E make_directory ${GENERATED_DIR}
  COMMAND ${GEN_SHIFTED_WAV_EXECUTABLE} jingle5_8bit.pcm ${GENERATED_DIR}/shiftedWavData.h shifted_wav_data
  COMMAND ${GEN_SHIFTED_WAV_EXECUTABLE} 1khz_8bit.pcm ${GENERATED_DIR}/shiftedWavData1.h shifted_wav_data1
  COMMAND ${GEN_SHIFTED_WAV_EXECUTABLE} 500hz_8bit.pcm ${GENERATED_DIR}/shiftedWavData2.h shifted_wav_data2
  COMMAND ${GEN_SHIFTED_WAV_EXECUTABLE} step_8bit.pcm ${GENERATED_DIR}/shiftedWavData3.h shifted_wav_data3
  COMMAND ${GEN_SHIFTED_WAV_EXECUTABLE} 2khz_8bit.pcm ${GENERATED_DIR}/shiftedWavData4.h shifted_wav_data4
  DEPENDS ${GEN_SHIFTED_WAV_EXECUTABLE} ${PCM_FILES}
  WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
  COMMENT "Generating shiftedWavData*.h"
  VERBATIM
)

add_custom_target(GenShiftedWavData DEPENDS ${SHIFTED_HEADERS})
