cmake_minimum_required(VERSION 3.22)
project(MoiSelection LANGUAGES CXX)
add_library(MoiSelection SHARED selection.cpp)
target_link_libraries(MoiSelection PRIVATE ole32 oleaut32)
