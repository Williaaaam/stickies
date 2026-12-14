QT += core gui qml quick quickcontrols2 network

CONFIG += c++17 release
TARGET = stickies
TEMPLATE = app

INCLUDEPATH += /usr/include/LayerShellQt
LIBS += -lLayerShellQtInterface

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
