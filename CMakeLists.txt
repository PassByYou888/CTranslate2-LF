cmake_minimum_required(VERSION 3.24)
project(ct2_lf_service C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_C_STANDARD 11)

# Backend variant to build:
#   cpu -> CTranslate2 CPU/Ruy backend
#   gpu -> CTranslate2 CUDA + CPU/Ruy fallback backend
set(CT2LF_BACKEND "cpu" CACHE STRING "Backend variant to build: cpu or gpu")
set_property(CACHE CT2LF_BACKEND PROPERTY STRINGS cpu gpu)
string(TOLOWER "${CT2LF_BACKEND}" CT2LF_BACKEND)

# Build the bundled CTranslate2 C++ engine together with the LingoFuse service.
# The full upstream C++ source lives in <repo>/ctranslate2/ (CTranslate2 4.9.4).
option(CT2LF_BUNDLED_CT2 "Build CTranslate2 from the bundled ct2 source tree" ON)
option(CT2LF_BUILD_CT2_CLI "Also build the bundled ct2-translator CLI" ON)
set(CT2_VENDOR_DIR "${CMAKE_CURRENT_SOURCE_DIR}/ctranslate2" CACHE PATH "Bundled CTranslate2 source root")
set(CT2_VENDOR_BUILD_DIR "${CMAKE_BINARY_DIR}/ctranslate2-build" CACHE PATH "CMake build directory for bundled CTranslate2")

# Build the bundled SentencePiece 0.2.1 static library as well (no prebuilt .lib needed).
option(CT2LF_BUNDLED_SPM "Build SentencePiece from third_party/sentencepiece-0.2.1" ON)
set(SPM_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/third_party/sentencepiece-0.2.1" CACHE PATH "SentencePiece source root")

# Optional external prebuilt CTranslate2 fallback (CT2LF_BUNDLED_CT2=OFF).
set(CT2_ROOT "D:/git/CTranslate2" CACHE PATH "External CTranslate2 source root (prebuilt mode only)")
if(CT2LF_BACKEND STREQUAL "gpu")
  set(CT2_BUILD_SUBDIR "build-cuda")
else()
  set(CT2_BUILD_SUBDIR "build")
endif()
set(CT2_LIB "${CT2_ROOT}/${CT2_BUILD_SUBDIR}/Release/ctranslate2.lib" CACHE FILEPATH "External CTranslate2 import library (prebuilt mode only)")
set(CT2_DLL "${CT2_ROOT}/${CT2_BUILD_SUBDIR}/Release/ctranslate2.dll")

# Runtime staging directories.  LingoFuse runtime DLLs are required at runtime
# (the wrapper loads them with LoadLibrary): LingoFuse64.dll, z_ipc_64.dll,
# mimalloc64.dll, mimalloc-redirect.dll.  They are never committed to Git.
set(LINGOFUSE_BIN_DIR "X:/LingoFuse/Binary" CACHE PATH "Directory containing LingoFuse64.dll, z_ipc_64.dll, mimalloc64.dll, mimalloc-redirect.dll")
set(CUDA_BIN_DIR "C:/Program Files/NVIDIA GPU Computing Toolkit/CUDA/v12.6/bin" CACHE PATH "CUDA runtime DLL directory (gpu variant staging)")

# ---- CTranslate2 engine -----------------------------------------------------
if(CT2LF_BUNDLED_CT2)
  if(NOT EXISTS "${CT2_VENDOR_DIR}/CMakeLists.txt")
    message(FATAL_ERROR "Bundled CTranslate2 source not found at ${CT2_VENDOR_DIR}")
  endif()

  set(WITH_MKL OFF CACHE BOOL "" FORCE)
  set(WITH_DNNL OFF CACHE BOOL "" FORCE)
  set(WITH_ACCELERATE OFF CACHE BOOL "" FORCE)
  set(WITH_OPENBLAS OFF CACHE BOOL "" FORCE)
  set(WITH_RUY ON CACHE BOOL "" FORCE)
  set(WITH_CUDNN OFF CACHE BOOL "" FORCE)
  set(WITH_TENSOR_PARALLEL OFF CACHE BOOL "" FORCE)
  set(WITH_FLASH_ATTN OFF CACHE BOOL "" FORCE)
  set(OPENMP_RUNTIME COMP CACHE STRING "" FORCE)
  set(BUILD_TESTS OFF CACHE BOOL "" FORCE)
  if(CT2LF_BUILD_CT2_CLI)
    set(BUILD_CLI ON CACHE BOOL "" FORCE)
  else()
    set(BUILD_CLI OFF CACHE BOOL "" FORCE)
  endif()
  if(CT2LF_BACKEND STREQUAL "gpu")
    set(WITH_CUDA ON CACHE BOOL "" FORCE)
    if(NOT DEFINED CMAKE_CUDA_ARCHITECTURES OR CMAKE_CUDA_ARCHITECTURES STREQUAL "")
      set(CMAKE_CUDA_ARCHITECTURES "61-real;75-real;86-real;89-real;86-virtual" CACHE STRING "CUDA architectures for the GPU variant" FORCE)
    endif()
  else()
    set(WITH_CUDA OFF CACHE BOOL "" FORCE)
  endif()

  add_subdirectory("${CT2_VENDOR_DIR}" "${CT2_VENDOR_BUILD_DIR}")
  set(CT2_LIB_TARGET ctranslate2)
  set(CT2_RUNTIME_DLL "$<TARGET_FILE:ctranslate2>")
  set(CT2_INCLUDE_DIRS "${CT2_VENDOR_DIR}/include" "${CT2_VENDOR_BUILD_DIR}")
else()
  set(CT2_LIB_TARGET "${CT2_LIB}")
  set(CT2_RUNTIME_DLL "${CT2_DLL}")
  set(CT2_INCLUDE_DIRS "${CT2_ROOT}/include")
endif()

# ---- SentencePiece ----------------------------------------------------------
if(CT2LF_BUNDLED_SPM)
  if(NOT EXISTS "${SPM_ROOT}/CMakeLists.txt")
    message(FATAL_ERROR "Bundled SentencePiece source not found at ${SPM_ROOT}")
  endif()
  set(SPM_ENABLE_SHARED OFF CACHE BOOL "" FORCE)
  set(SPM_BUILD_TEST OFF CACHE BOOL "" FORCE)
  set(SPM_ENABLE_TCMALLOC OFF CACHE BOOL "" FORCE)
  add_subdirectory("${SPM_ROOT}" "${CMAKE_BINARY_DIR}/sentencepiece")
  set(SPM_LIB_TARGET sentencepiece-static)
  set(SPM_INCLUDE_DIRS
    "${SPM_ROOT}/src"
    "${SPM_ROOT}/src/builtin_pb"
    "${CMAKE_BINARY_DIR}/sentencepiece/src"
    "${CMAKE_BINARY_DIR}/sentencepiece")
else()
  set(SPM_LIB "${CMAKE_CURRENT_SOURCE_DIR}/third_party/sentencepiece-build/src/Release/sentencepiece.lib"
      CACHE FILEPATH "Prebuilt SentencePiece static library")
  set(SPM_LIB_TARGET "${SPM_LIB}")
  set(SPM_INCLUDE_DIRS
    "${SPM_ROOT}/src"
    "${SPM_ROOT}/src/builtin_pb")
endif()

# ---- CT2-LF service ---------------------------------------------------------
add_executable(ct2_lf_service
  src/ct2_lf_service.cpp
  LF/LingoFuse.c)

target_include_directories(ct2_lf_service PRIVATE
  ${CMAKE_CURRENT_SOURCE_DIR}/LF
  ${CMAKE_CURRENT_SOURCE_DIR}/include
  ${CT2_INCLUDE_DIRS}
  ${SPM_INCLUDE_DIRS})

target_compile_definitions(ct2_lf_service PRIVATE
  _CRT_SECURE_NO_WARNINGS
  NOMINMAX
  WIN32_LEAN_AND_MEAN)

if(CT2LF_BACKEND STREQUAL "gpu")
  target_compile_definitions(ct2_lf_service PRIVATE
    CT2LF_GPU_BUILD=1
    CT2LF_BACKEND_NAME="gpu")
else()
  target_compile_definitions(ct2_lf_service PRIVATE
    CT2LF_BACKEND_NAME="cpu")
endif()

if(MSVC)
  target_compile_options(ct2_lf_service PRIVATE
    $<$<COMPILE_LANGUAGE:CXX>:/utf-8 /EHsc /W3 /O2>
    $<$<COMPILE_LANGUAGE:C>:/W3 /O2>)
endif()

target_link_libraries(ct2_lf_service PRIVATE
  ${CT2_LIB_TARGET}
  ${SPM_LIB_TARGET})

# Stage runtime DLLs next to the exe so build\Release\ (and copied deploy
# folders) are self-contained: CTranslate2 + LingoFuse (+ CUDA runtime for gpu).
add_custom_command(TARGET ct2_lf_service POST_BUILD
  COMMAND ${CMAKE_COMMAND} -E copy_if_different "${CT2_RUNTIME_DLL}" "$<TARGET_FILE_DIR:ct2_lf_service>"
  COMMENT "Staging ctranslate2 runtime next to ct2_lf_service.exe (${CT2LF_BACKEND} variant)")

foreach(lf_dll LingoFuse64.dll z_ipc_64.dll mimalloc64.dll mimalloc-redirect.dll)
  if(EXISTS "${LINGOFUSE_BIN_DIR}/${lf_dll}")
    add_custom_command(TARGET ct2_lf_service POST_BUILD
      COMMAND ${CMAKE_COMMAND} -E copy_if_different "${LINGOFUSE_BIN_DIR}/${lf_dll}" "$<TARGET_FILE_DIR:ct2_lf_service>"
      COMMENT "Staging LingoFuse runtime ${lf_dll}")
  else()
    message(WARNING "LingoFuse runtime DLL not found (copy it manually to the output directory): ${LINGOFUSE_BIN_DIR}/${lf_dll}")
  endif()
endforeach()

if(CT2LF_BACKEND STREQUAL "gpu")
  foreach(cuda_dll cudart64_12.dll cublasLt64_12.dll cublas64_12.dll)
    if(EXISTS "${CUDA_BIN_DIR}/${cuda_dll}")
      add_custom_command(TARGET ct2_lf_service POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E copy_if_different "${CUDA_BIN_DIR}/${cuda_dll}" "$<TARGET_FILE_DIR:ct2_lf_service>"
        COMMENT "Staging ${cuda_dll} next to ct2_lf_service.exe")
    else()
      message(WARNING "CUDA runtime DLL not found (copy it manually for the gpu variant): ${CUDA_BIN_DIR}/${cuda_dll}")
    endif()
  endforeach()
endif()