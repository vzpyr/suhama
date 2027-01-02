cmake_minimum_required(VERSION 3.13)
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

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME}
  "main.cc"
  "mpris_service.cc"
  "my_application.cc"
  "platform_channels.cc"
  "${SUHAMA_RESOURCES_SOURCE}"
  "${CMAKE_SOURCE_DIR}/../native/waifu2x_engine.cpp"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
)

# Apply the standard set of build settings. This can be removed for applications
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Add preprocessor definitions for the application ID.
add_definitions(-DAPPLICATION_ID="${APPLICATION_ID}")

# Add dependency libraries. Add any application-specific dependencies here.
target_link_libraries(${BINARY_NAME} PRIVATE
  "LINKER:--push-state,--no-as-needed"
  gcc_s
  "LINKER:--pop-state"
)
target_link_libraries(${BINARY_NAME} PRIVATE flutter)
target_link_libraries(${BINARY_NAME} PRIVATE PkgConfig::GTK)
target_link_libraries(${BINARY_NAME} PRIVATE ncnn)
target_link_libraries(${BINARY_NAME} PRIVATE Threads::Threads)

target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")
target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}/../native")
