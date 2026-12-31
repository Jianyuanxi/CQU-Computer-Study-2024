# 两个原生库：
#   libanalyzer.so  解码取 PCM + FFT 频谱 + 节拍检测（导入歌曲时跑一次，结果缓存）
#   libvisual.so    XComponent + OpenGL ES 3.0 律动渲染（独立渲染线程）
cmake_minimum_required(VERSION 3.5.0)
project(slqj)
set(CMAKE_CXX_STANDARD 17)
add_library(analyzer SHARED analyzer.cpp)
target_link_libraries(analyzer PUBLIC libace_napi.z.so libhilog_ndk.z.so
    libnative_media_codecbase.so libnative_media_core.so libnative_media_acodec.so
    libnative_media_avdemuxer.so libnative_media_avsource.so)
add_library(visual SHARED visual.cpp)
target_link_libraries(visual PUBLIC libace_napi.z.so libace_ndk.z.so libhilog_ndk.z.so
    libEGL.so libGLESv3.so libnative_window.so)
