cmake_minimum_required(VERSION 4.1.2)

project("structural_analysis_fea_3d")

add_library(${CMAKE_PROJECT_NAME} SHARED
        native-lib.cpp
        AnalysisModel.cpp
        frd_converter.cpp
        ProjectStore.cpp
        OcctPrimitivesJNI.cpp
        OcctBooleanJNI.cpp)

# Garantizar alineación PT_LOAD >= 16 KiB en las 5 ABI Android (incluyendo 32 bits y riscv64)
target_link_options(${CMAKE_PROJECT_NAME} PRIVATE -Wl,-z,max-page-size=16384)

if (NOT DEFINED CAE_PREFIX_ROOT)
    set(CAE_PREFIX_ROOT "/tmp/cae-android/prefix")
endif()
if (NOT DEFINED CAE_RUNTIME_JNILIBS_DIR)
    set(CAE_RUNTIME_JNILIBS_DIR "${CMAKE_SOURCE_DIR}/../jniLibs")
endif()

set(OCCT_INCLUDE_DIR "${CAE_PREFIX_ROOT}/${ANDROID_ABI}/include/opencascade")
set(OCCT_LIBS_DIR "${CAE_RUNTIME_JNILIBS_DIR}/${ANDROID_ABI}")
if (NOT EXISTS "${OCCT_LIBS_DIR}/libTKernel.so")
    set(OCCT_LIBS_DIR "${CAE_PREFIX_ROOT}/${ANDROID_ABI}/lib")
endif()

target_include_directories(${CMAKE_PROJECT_NAME} PRIVATE
        include
        ${OCCT_INCLUDE_DIR})

function(import_occt_lib LIB_NAME PHYSICAL_NAME)
    add_library(${LIB_NAME} SHARED IMPORTED)
    set_target_properties(${LIB_NAME} PROPERTIES IMPORTED_LOCATION "${OCCT_LIBS_DIR}/lib${PHYSICAL_NAME}.so")
endfunction()

import_occt_lib(TKPrim TKPrim)
import_occt_lib(TKTopAlgo TKTopAlgo)
import_occt_lib(TKBO TKBO)
import_occt_lib(TKBool TKBool)
import_occt_lib(TKBRep TKBRep)
import_occt_lib(TKMath TKMath)
import_occt_lib(TKernel TKernel)
import_occt_lib(TKGeomBase TKGeomBase)
import_occt_lib(TKG3d TKG3d)
import_occt_lib(TKG2d TKG2d)
import_occt_lib(TKFillet TKFillet)

target_link_libraries(${CMAKE_PROJECT_NAME}
        android
        log
        TKPrim
        TKTopAlgo
        TKBO
        TKBool
        TKBRep
        TKMath
        TKernel
        TKGeomBase
        TKG3d
        TKG2d
        TKFillet)
