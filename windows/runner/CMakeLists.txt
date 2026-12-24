cmake_minimum_required(VERSION 3.22)
project(runner LANGUAGES CXX)

set(SUHAMA_NCNN_VERSION "20261020")
set(SUHAMA_NCNN_CACHE "${CMAKE_SOURCE_DIR}/../build/ncnn")
set(SUHAMA_NCNN_SOURCE "${SUHAMA_NCNN_CACHE}/windows")
set(SUHAMA_NCNN_ROOT "${SUHAMA_NCNN_SOURCE}/ncnn-${SUHAMA_NCNN_VERSION}-windows-vs2022-shared")
set(SUHAMA_NCNN_ARCHIVE "${SUHAMA_NCNN_CACHE}/ncnn-${SUHAMA_NCNN_VERSION}-windows-vs2022-shared.zip")
if(NOT EXISTS "${SUHAMA_NCNN_ROOT}/x64/lib/cmake/ncnn/ncnnConfig.cmake")
  file(MAKE_DIRECTORY "${SUHAMA_NCNN_CACHE}")
  if(NOT EXISTS "${SUHAMA_NCNN_ARCHIVE}")
    file(DOWNLOAD "https://github.com/Tencent/ncnn/releases/download/${SUHAMA_NCNN_VERSION}/ncnn-${SUHAMA_NCNN_VERSION}-windows-vs2022-shared.zip" "${SUHAMA_NCNN_ARCHIVE}" STATUS SUHAMA_NCNN_DOWNLOAD_STATUS)
    list(GET SUHAMA_NCNN_DOWNLOAD_STATUS 0 SUHAMA_NCNN_DOWNLOAD_CODE)
    if(NOT SUHAMA_NCNN_DOWNLOAD_CODE EQUAL 0)
      message(FATAL_ERROR "Could not download ncnn release archive")
    endif()
  endif()
  file(ARCHIVE_EXTRACT INPUT "${SUHAMA_NCNN_ARCHIVE}" DESTINATION "${SUHAMA_NCNN_SOURCE}")
endif()
find_package(OpenMP REQUIRED)
find_package(Threads REQUIRED)
find_package(ncnn CONFIG REQUIRED PATHS "${SUHAMA_NCNN_ROOT}/x64/lib/cmake/ncnn" NO_DEFAULT_PATH)

add_executable(${BINARY_NAME} WIN32
  "flutter_window.cpp"
  "main.cpp"
  "platform_channels.cc"
  "utils.cpp"
  "win32_window.cpp"
  "${CMAKE_SOURCE_DIR}/../native/waifu2x_engine.cc"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
  "Runner.rc"
  "runner.exe.manifest"
)

apply_standard_settings(${BINARY_NAME})

target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION=\"${FLUTTER_VERSION}\"")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MAJOR=${FLUTTER_VERSION_MAJOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MINOR=${FLUTTER_VERSION_MINOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_PATCH=${FLUTTER_VERSION_PATCH}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_BUILD=${FLUTTER_VERSION_BUILD}")
target_compile_definitions(${BINARY_NAME} PRIVATE "NOMINMAX")

target_link_libraries(${BINARY_NAME} PRIVATE flutter flutter_wrapper_app)
target_link_libraries(${BINARY_NAME} PRIVATE "dwmapi.lib")
target_link_libraries(${BINARY_NAME} PRIVATE "shell32.lib")
target_link_libraries(${BINARY_NAME} PRIVATE "ole32.lib")
target_link_libraries(${BINARY_NAME} PRIVATE ncnn)
target_link_libraries(${BINARY_NAME} PRIVATE Threads::Threads)
target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")
target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}/../native")

add_custom_command(TARGET ${BINARY_NAME} POST_BUILD
  COMMAND ${CMAKE_COMMAND} -E copy_if_different
    "${SUHAMA_NCNN_ROOT}/x64/bin/ncnn.dll"
    "$<TARGET_FILE_DIR:${BINARY_NAME}>/ncnn.dll"
)

add_dependencies(${BINARY_NAME} flutter_assemble)
