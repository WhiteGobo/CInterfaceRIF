cmake_minimum_required(VERSION 3.25)
set(CMAKE_C_FLAGS "-g") #enable lines in memtest

project(CInterfaceRIF VERSION 0.2.0 LANGUAGES C)

#list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")
include(packages.cmake)

add_subdirectory(src)

enable_testing()

add_subdirectory(test)
