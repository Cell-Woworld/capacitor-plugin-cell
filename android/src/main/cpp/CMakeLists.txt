cmake_minimum_required(VERSION 3.22.1)
project(CellPluginJni)

set(CMAKE_CXX_STANDARD 20)

# Define BUILD_TYPE based on CMAKE_BUILD_TYPE, defaulting to Release
# Gradle release variant requests RelWithDebInfo; kernel/modules build a real
# RelWithDebInfo variant (optimized + _DEBUG for LOG_D), so link those artifacts.
if (NOT CMAKE_BUILD_TYPE OR CMAKE_BUILD_TYPE STREQUAL "")
    set(BUILD_TYPE "Release")
elseif(CMAKE_BUILD_TYPE STREQUAL "RelWithDebInfo")
    set(BUILD_TYPE "RelWithDebInfo")
else()
    set(BUILD_TYPE "${CMAKE_BUILD_TYPE}")
endif()

# Paths
set(KERNEL_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../../../../../kernel")
set(MODULES_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../../../../../modules")

# Includes
include_directories(
    ${KERNEL_ROOT}/inc
    ${KERNEL_ROOT}/inc/internal/utils
    ${KERNEL_ROOT}/inc/external
    ${KERNEL_ROOT}/Cell/proto
    ${KERNEL_ROOT}/Chromosome/proto
    ${KERNEL_ROOT}/TCPsocket/proto
    ${KERNEL_ROOT}/Websocket/proto
    ${KERNEL_ROOT}/AndroidPathway/proto
    $ENV{PROTOBUF}/src
    $ENV{PROTOBUF}/third_party/abseil-cpp
)

# Find pre-built static libraries (using ${BUILD_TYPE} in path)
add_library(Cell STATIC IMPORTED)
set_target_properties(Cell PROPERTIES IMPORTED_LOCATION
    ${KERNEL_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/Cell/libCell.a)

add_library(Chromosome STATIC IMPORTED)
set_target_properties(Chromosome PROPERTIES IMPORTED_LOCATION
    ${KERNEL_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/Chromosome/libChromosome.a)

add_library(DNA STATIC IMPORTED)
set_target_properties(DNA PROPERTIES IMPORTED_LOCATION
    ${KERNEL_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/DNA/libDNA.a)

add_library(RNA STATIC IMPORTED)
set_target_properties(RNA PROPERTIES IMPORTED_LOCATION
    ${KERNEL_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/RNA/libRNA.a)

add_library(mRNA STATIC IMPORTED)
set_target_properties(mRNA PROPERTIES IMPORTED_LOCATION
    ${KERNEL_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/mRNA/libmRNA.a)

add_library(mtDNA STATIC IMPORTED)
set_target_properties(mtDNA PROPERTIES IMPORTED_LOCATION
    ${KERNEL_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/mtDNA/libmtDNA.a)

add_library(Model STATIC IMPORTED)
set_target_properties(Model PROPERTIES IMPORTED_LOCATION
    ${KERNEL_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/Model/libModel.a)

add_library(unzip STATIC IMPORTED)
set_target_properties(unzip PROPERTIES IMPORTED_LOCATION
    ${KERNEL_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/ndk-unzip/libunzip.a)

add_library(uuid STATIC IMPORTED)
set_target_properties(uuid PROPERTIES IMPORTED_LOCATION
    ${KERNEL_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/uuid/libuuid.a)


add_library(StateMachine STATIC IMPORTED)
set_target_properties(StateMachine PROPERTIES IMPORTED_LOCATION
    ${KERNEL_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/StateMachine/StateMachine/libStateMachine.a)

add_library(AndroidPathway STATIC IMPORTED)
set_target_properties(AndroidPathway PROPERTIES IMPORTED_LOCATION
    ${KERNEL_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/AndroidPathway/libAndroidPathway.a)

# TCPsocket - used by RelayClientModule for P2P TCP relay connections (no OpenSSL on Android)
add_library(TCPsocket STATIC IMPORTED)
set_target_properties(TCPsocket PROPERTIES IMPORTED_LOCATION
    ${KERNEL_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/TCPsocket/libTCPsocket.a)

add_library(socket STATIC IMPORTED)
set_target_properties(socket PROPERTIES IMPORTED_LOCATION
    ${KERNEL_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/${BUILD_TYPE}/lib/libsocket.a)


# Using ${BUILD_TYPE} for MODULES_ROOT libraries
add_library(FileIO STATIC IMPORTED)
set_target_properties(FileIO PROPERTIES IMPORTED_LOCATION
    ${MODULES_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/FileIO/libFileIO.a)

add_library(Timer STATIC IMPORTED)
set_target_properties(Timer PROPERTIES IMPORTED_LOCATION
    ${MODULES_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/Timer/libTimer.a)

add_library(VuetifyKits STATIC IMPORTED)
set_target_properties(VuetifyKits PROPERTIES IMPORTED_LOCATION
    ${MODULES_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/VuetifyKits/libVuetifyKits.a)

add_library(Converter STATIC IMPORTED)
set_target_properties(Converter PROPERTIES IMPORTED_LOCATION
    ${MODULES_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/Converter/libConverter.a)

add_library(SQLite STATIC IMPORTED)
set_target_properties(SQLite PROPERTIES IMPORTED_LOCATION
    ${MODULES_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/SQLite/libSQLite.a)

if (NOT DEFINED ENV{OPENSSL_ROOT_DIR} OR "$ENV{OPENSSL_ROOT_DIR}" STREQUAL "")
    message(FATAL_ERROR "OPENSSL_ROOT_DIR environment variable is not set (expected OpenSSL arm64-android root)")
endif()

add_library(crypto STATIC IMPORTED)
set_target_properties(crypto PROPERTIES IMPORTED_LOCATION
    "$ENV{OPENSSL_ROOT_DIR}/lib/libcrypto.a")

add_library(ssl STATIC IMPORTED)
set_target_properties(ssl PROPERTIES IMPORTED_LOCATION
    "$ENV{OPENSSL_ROOT_DIR}/lib/libssl.a")

add_library(onnxruntime SHARED IMPORTED)
set_target_properties(onnxruntime PROPERTIES IMPORTED_LOCATION
    "${CMAKE_CURRENT_SOURCE_DIR}/../jniLibs/${ANDROID_ABI}/libonnxruntime.so")

add_library(Barcode STATIC IMPORTED)
set_target_properties(Barcode PROPERTIES IMPORTED_LOCATION
    ${MODULES_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/Barcode/libBarcode.a)

add_library(Voiceprint STATIC IMPORTED)
set_target_properties(Voiceprint PROPERTIES IMPORTED_LOCATION
    ${MODULES_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/Voiceprint/libVoiceprint.a)

add_library(FirebasePush STATIC IMPORTED)
set_target_properties(FirebasePush PROPERTIES IMPORTED_LOCATION
    ${MODULES_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/FirebasePush/libFirebasePush.a)

add_library(RestfulAgent STATIC IMPORTED)
set_target_properties(RestfulAgent PROPERTIES IMPORTED_LOCATION
    ${MODULES_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/RestfulAgent/libRestfulAgent.a)

add_library(STT STATIC IMPORTED)
set_target_properties(STT PROPERTIES IMPORTED_LOCATION
    ${MODULES_ROOT}/build_android_${ANDROID_ABI}_${BUILD_TYPE}/STT/libSTT.a)

# Protocol Buffers Library (Paths remain fixed as per requirement 2)
add_library(Protobuf STATIC IMPORTED)
set_target_properties(Protobuf PROPERTIES IMPORTED_LOCATION
    $ENV{PROTOBUF}/bin/Android/${ANDROID_ABI}/lib/libprotobuf.a)

file(GLOB ABSL_LIBS "$ENV{PROTOBUF}/bin/Android/${ANDROID_ABI}/absl/libabsl_*.a")
file(GLOB UTF8_LIBS "$ENV{PROTOBUF}/bin/Android/${ANDROID_ABI}/absl/libutf8_*.a")


# JNI Bridge
add_library(
    Cell-jni
    SHARED
    JniBridge.cpp
)

target_compile_definitions(Cell-jni PRIVATE STATIC_API)

find_library(log-lib log)

target_link_libraries(
    Cell-jni
    Cell
    TCPsocket
    socket
    Chromosome
    DNA
    RNA
    mRNA
    mtDNA
    Model
    StateMachine
    AndroidPathway
    FileIO
    Timer
    VuetifyKits
    Converter
    SQLite
    crypto
    ssl
    onnxruntime
    Barcode
    Voiceprint
    FirebasePush
    RestfulAgent
    STT
    unzip
    uuid
    Protobuf
    ${ABSL_LIBS}
    ${UTF8_LIBS}
    ${log-lib}
    c++abi
    z
    android
)
