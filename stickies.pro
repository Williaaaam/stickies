QT += core gui widgets qml quick quickcontrols2 network

CONFIG += c++17 release
TARGET = stickies
TEMPLATE = app

unix:!macx {
    DEFINES += HAVE_LAYERSHELL
    INCLUDEPATH += /usr/include/LayerShellQt
    LIBS += -lLayerShellQtInterface
}

win32 {
    HEADERS += src/platform_desktop.h
    SOURCES += src/platform_win.cpp
    RC_FILE = packaging/windows/stickies.rc
    LIBS += -luser32
}

macx {
    HEADERS += src/platform_desktop.h
    OBJECTIVE_SOURCES += src/platform_mac.mm
    ICON = packaging/macos/stickies.icns
    LIBS += -framework AppKit -framework CoreGraphics
}

HEADERS += \
    src/backend.h \
    src/layershell.h \
    src/theme.h \
    src/translator.h

SOURCES += \
    src/main.cpp \
    src/backend.cpp \
    src/layershell.cpp \
    src/theme.cpp \
    src/translator.cpp

RESOURCES += src/resources.qrc
