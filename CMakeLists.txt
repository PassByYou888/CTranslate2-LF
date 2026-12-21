cmake_minimum_required(VERSION 3.20)
project(ct2_lf_service C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_C_STANDARD 11)

# Backend variant to build:
#   cpu -> links against D:/git/CTranslate2/build (CPU/Ruy only)
#   gpu -> links against D:/git/CTranslate2/build-cuda (CUDA 12.6 + CPU/Ruy fallback)
set(CT2LF_BACKEND "cpu" CACHE STRING "Backend variant to build: cpu or gpu")
set_property(CACHE CT2LF_BACKEND PROPERTY STRINGS cpu gpu)
string(TOLOWER "${CT2LF_BACKEND}" CT2LF_BACKEND)

# Locally built CTranslate2 source root and per-variant build directory.
set(CT2_ROOT "D:/git/CTranslate2" CACHE PATH "CTranslate2 source root")
if(CT2LF_BACKEND STREQUAL "gpu")
  set(CT2_BUILD_SUBDIR "build-cuda")
else()
  set(CT2_BUILD_SUBDIR "build")
endif()
set(CT2_LIB "${CT2_ROOT}/${CT2_BUILD_SUBDIR}/Release/ctranslate2.lib" CACHE FILEPATH "CTranslate2 import library")
set(CT2_DLL "${CT2_ROOT}/${CT2_BUILD_SUBDIR}/Release/ctranslate2.dll")
set(CUDA_BIN_DIR "C:/Program Files/NVIDIA GPU Computing Toolkit/CUDA/v12.6/bin" CACHE PATH "CUDA runtime DLL directory (gpu variant staging)")

# SentencePiece 0.2.1 static build (third_party/sentencepiece-build)
set(SPM_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/third_party/sentencepiece-0.2.1" CACHE PATH "SentencePiece source root")
set(SPM_LIB "${CMAKE_CURRENT_SOURCE_DIR}/third_party/sentencepiece-build/src/Release/sentencepiece.lib"
    CACHE FILEPATH "SentencePiece static library")

add_executable(ct2_lf_service
  src/ct2_lf_service.cpp
  LF/LingoFuse.c)

target_include_directories(ct2_lf_service PRIVATE
  ${CMAKE_CURRENT_SOURCE_DIR}/LF
  ${CMAKE_CURRENT_SOURCE_DIR}/include
  ${CT2_ROOT}/include
  ${SPM_ROOT}/src
  ${SPM_ROOT}/src/builtin_pb)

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
  "${CT2_LIB}"
  "${SPM_LIB}")

# Stage runtime DLLs next to the exe so Release\ (and the deploy folders) are
# self-contained: ct2 + LingoFuse (+ CUDA runtime DLLs for the gpu variant).
add_custom_command(TARGET ct2_lf_service POST_BUILD
  COMMAND ${CMAKE_COMMAND} -E copy_if_different "${CT2_LIB}" "$<TARGET_FILE_DIR:ct2_lf_service>"
  COMMAND ${CMAKE_COMMAND} -E copy_if_different "${CT2_DLL}" "$<TARGET_FILE_DIR:ct2_lf_service>"
  COMMAND ${CMAKE_COMMAND} -E copy_if_different "X:/LingoFuse/Binary/LingoFuse64.dll" "$<TARGET_FILE_DIR:ct2_lf_service>"
  COMMAND ${CMAKE_COMMAND} -E copy_if_different "X:/LingoFuse/Binary/z_ipc_64.dll" "$<TARGET_FILE_DIR:ct2_lf_service>"
  COMMAND ${CMAKE_COMMAND} -E copy_if_different "X:/LingoFuse/Binary/mimalloc64.dll" "$<TARGET_FILE_DIR:ct2_lf_service>"
  COMMAND ${CMAKE_COMMAND} -E copy_if_different "X:/LingoFuse/Binary/mimalloc-redirect.dll" "$<TARGET_FILE_DIR:ct2_lf_service>"
  COMMENT "Staging runtime DLLs next to ct2_lf_service.exe (${CT2LF_BACKEND} variant)")

if(CT2LF_BACKEND STREQUAL "gpu")
  foreach(cuda_dll cudart64_12.dll cublasLt64_12.dll cublas64_12.dll)
    if(EXISTS "${CUDA_BIN_DIR}/${cuda_dll}")
      add_custom_command(TARGET ct2_lf_service POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E copy_if_different "${CUDA_BIN_DIR}/${cuda_dll}" "$<TARGET_FILE_DIR:ct2_lf_service>"
        COMMENT "Staging ${cuda_dll} next to ct2_lf_service.exe")
    else()
      message(STATUS "CUDA runtime DLL not found (not staged): ${CUDA_BIN_DIR}/${cuda_dll}")
    endif()
  endforeach()
endif()