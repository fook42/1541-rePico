cmake_minimum_required(VERSION 3.21)

### build dali-packer ...
find_program(ACME_TOOL "acme" PATHS "/usr/local/bin;/usr/bin;/bin" NO_CACHE )

set(DALI_WORKDIR ${CMAKE_CURRENT_SOURCE_DIR}/bitfire)
set(DALI_EXECUTABLE ${DALI_WORKDIR}/packer/dali/dali)

if(ACME_TOOL)
      add_custom_command(
            WORKING_DIRECTORY ${DALI_WORKDIR}
            OUTPUT ${DALI_EXECUTABLE}
            COMMAND make dali
      )
else()
      MESSAGE(FATAL_ERROR "### ACME compiler not found - Dali packer can not be created!!! ###")
endif()


add_custom_target(GenDali ALL
      DEPENDS ${DALI_EXECUTABLE})

add_executable(dali_tool IMPORTED GLOBAL)

set_property(TARGET dali_tool PROPERTY IMPORTED_LOCATION ${DALI_EXECUTABLE} )

### build tok64 ...

set(TOK64_WORKDIR ${CMAKE_CURRENT_SOURCE_DIR}/tok64)
set(TOK64_EXECUTABLE ${TOK64_WORKDIR}/tok64)

add_custom_command(
	WORKING_DIRECTORY ${TOK64_WORKDIR}
	OUTPUT ${TOK64_EXECUTABLE}
	COMMAND make tok64
)

add_custom_target(GenTok64 ALL
      DEPENDS ${TOK64_EXECUTABLE})

add_executable(tok64_tool IMPORTED GLOBAL)

set_property(TARGET tok64_tool PROPERTY IMPORTED_LOCATION ${TOK64_EXECUTABLE} )

# gen_shifted_wav is built by firmware/sounds/CMakeLists.txt (GenShiftedWavData),
# which also generates the shiftedWavData*.h headers from it.

