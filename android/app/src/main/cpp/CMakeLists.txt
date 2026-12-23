cmake_minimum_required(VERSION 3.22.1)
project(suhama_waifu2x)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(ncnn_DIR "${NCNN_DIR}/${ANDROID_ABI}/lib/cmake/ncnn")
find_package(ncnn REQUIRED)

add_library(suhama_waifu2x SHARED waifu2x_jni.cpp)

target_compile_options(suhama_waifu2x PRIVATE -O3)

target_link_libraries(
    suhama_waifu2x
    ncnn
    jnigraphics
    android
    log
)
