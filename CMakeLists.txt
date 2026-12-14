cmake_minimum_required(VERSION 3.21)

project(stickies VERSION 0.1.0 LANGUAGES CXX)

if(APPLE)
    enable_language(OBJCXX)
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Widgets Qml Quick QuickControls2 Network)

# Xcode 26+ removed the deprecated AGL framework; strip it if an older Qt
# WrapOpenGL target still lists it.
if(APPLE AND TARGET WrapOpenGL::WrapOpenGL)
    get_target_property(_wrap_opengl_libs WrapOpenGL::WrapOpenGL INTERFACE_LINK_LIBRARIES)
    if(_wrap_opengl_libs)
        list(REMOVE_ITEM _wrap_opengl_libs "-framework AGL")
        set_target_properties(WrapOpenGL::WrapOpenGL PROPERTIES INTERFACE_LINK_LIBRARIES "${_wrap_opengl_libs}")
    endif()
endif()

set(STICKIES_SOURCES
    src/main.cpp
    src/backend.cpp
    src/backend.h
    src/layershell.cpp
    src/layershell.h
    src/theme.cpp
    src/theme.h
    src/translator.cpp
    src/translator.h
    src/resources.qrc
)

if(WIN32)
    list(APPEND STICKIES_SOURCES
        src/platform_desktop.h
        src/platform_win.cpp
        packaging/windows/stickies.rc
    )
elseif(APPLE)
    set(MACOS_ICON "${CMAKE_CURRENT_SOURCE_DIR}/packaging/macos/stickies.icns")
    set_source_files_properties("${MACOS_ICON}" PROPERTIES MACOSX_PACKAGE_LOCATION "Resources")
    list(APPEND STICKIES_SOURCES
        src/platform_desktop.h
        src/platform_mac.mm
        "${MACOS_ICON}"
    )
endif()

add_executable(stickies ${STICKIES_SOURCES})

target_link_libraries(stickies PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Widgets
    Qt6::Qml
    Qt6::Quick
    Qt6::QuickControls2
    Qt6::Network
)

if(WIN32)
    set_target_properties(stickies PROPERTIES
        WIN32_EXECUTABLE TRUE
        OUTPUT_NAME "Stickies"
    )
    target_link_libraries(stickies PRIVATE user32)
elseif(APPLE)
    set_target_properties(stickies PROPERTIES
        MACOSX_BUNDLE TRUE
        OUTPUT_NAME "Stickies"
        MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_SOURCE_DIR}/packaging/macos/Info.plist.in"
    )
    target_link_libraries(stickies PRIVATE "-framework AppKit" "-framework CoreGraphics")
elseif(UNIX)
    find_package(LayerShellQt QUIET)
    if(LayerShellQt_FOUND)
        target_compile_definitions(stickies PRIVATE HAVE_LAYERSHELL)
        target_link_libraries(stickies PRIVATE LayerShellQt::Interface)
    else()
        find_library(LAYERSHELLQT_LIB LayerShellQtInterface)
        find_path(LAYERSHELLQT_INCLUDE LayerShellQt/Window PATHS /usr/include /usr/include/LayerShellQt)
        if(LAYERSHELLQT_LIB AND LAYERSHELLQT_INCLUDE)
            target_compile_definitions(stickies PRIVATE HAVE_LAYERSHELL)
            target_include_directories(stickies PRIVATE /usr/include/LayerShellQt "${LAYERSHELLQT_INCLUDE}")
            target_link_libraries(stickies PRIVATE "${LAYERSHELLQT_LIB}")
        endif()
    endif()
endif()

include(CTest)
if(BUILD_TESTING)
    find_package(Qt6 QUIET COMPONENTS Test)
    if(Qt6Test_FOUND)
        add_executable(stickies_tests
            tests/stickies_tests.cpp
            src/backend.cpp
            src/backend.h
            src/theme.cpp
            src/theme.h
            src/translator.cpp
            src/translator.h
        )
        target_include_directories(stickies_tests PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/src")
        target_link_libraries(stickies_tests PRIVATE
            Qt6::Core
            Qt6::Gui
            Qt6::Quick
            Qt6::QuickControls2
            Qt6::Test
        )
        add_test(NAME stickies_tests COMMAND stickies_tests)
        set_tests_properties(stickies_tests PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen")
    endif()
endif()
