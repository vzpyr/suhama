cmake_minimum_required(VERSION 3.22)
project(runner LANGUAGES CXX)

find_program(GLIB_COMPILE_RESOURCES glib-compile-resources REQUIRED)
set(SUHAMA_RESOURCES_SOURCE "${CMAKE_CURRENT_BINARY_DIR}/resources.cc")
add_custom_command(
  OUTPUT "${SUHAMA_RESOURCES_SOURCE}"
  COMMAND "${GLIB_COMPILE_RESOURCES}"
  "--sourcedir=${CMAKE_CURRENT_SOURCE_DIR}/resources"
  "--target=${SUHAMA_RESOURCES_SOURCE}"
  "--generate-source"
  "${CMAKE_CURRENT_SOURCE_DIR}/resources.gresource.xml"
  DEPENDS
  "${CMAKE_CURRENT_SOURCE_DIR}/resources.gresource.xml"
  "${CMAKE_CURRENT_SOURCE_DIR}/resources/app_icon.png"
)

add_executable(${BINARY_NAME}
  "main.cc"
  "my_application.cc"
  "platform_channels.cc"
  "${SUHAMA_RESOURCES_SOURCE}"
  "${CMAKE_SOURCE_DIR}/../native/waifu2x_engine.cc"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
)

apply_standard_settings(${BINARY_NAME})

add_definitions(-DAPPLICATION_ID="${APPLICATION_ID}")

target_link_libraries(${BINARY_NAME} PRIVATE flutter)
target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::GTK)
target_link_libraries(${BINARY_NAME} PRIVATE ncnn)
target_link_libraries(${BINARY_NAME} PRIVATE Threads::Threads)

target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")
target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}/../native")
