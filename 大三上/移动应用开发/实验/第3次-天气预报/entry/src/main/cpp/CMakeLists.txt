# 天空背景原生渲染库 libsky.so（XComponent + EGL + OpenGL ES 3.0）
cmake_minimum_required(VERSION 3.5.0)
project(sky)
set(CMAKE_CXX_STANDARD 17)
add_library(sky SHARED sky.cpp)
target_link_libraries(sky PUBLIC libace_napi.z.so libace_ndk.z.so libEGL.so libGLESv3.so libhilog_ndk.z.so)
