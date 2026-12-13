cmake_minimum_required(VERSION 3.24)
project(LeonidaNative LANGUAGES CXX)

# SDK kit: VISE-Offline-Luau-0.1.0-windows-x64 (pass -DCMAKE_PREFIX_PATH=<kit>)
find_package(VISE CONFIG REQUIRED)

add_library(leonida_native MODULE src/main.cpp src/scarlett.cpp)
target_link_libraries(leonida_native PRIVATE vise::sdk_cpp)
set_target_properties(leonida_native PROPERTIES PREFIX "" SUFFIX ".asi")

if(MSVC)
    target_compile_options(leonida_native PRIVATE /W4 /permissive- /utf-8)
endif()
