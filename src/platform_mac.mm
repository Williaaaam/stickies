#include "platform_desktop.h"

#include <QQuickWindow>
#include <QScreen>

#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>

void platformConfigureBoardWindow(QQuickWindow *window, QScreen *screen) {
    window->setFlags(Qt::FramelessWindowHint);
    if (screen) {
        window->setScreen(screen);
        window->setGeometry(screen->availableGeometry());
    } else {
        window->resize(1280, 800);
    }
}

void platformApplyBoardWindowNative(QQuickWindow *window) {
    NSView *view = reinterpret_cast<NSView *>(window->winId());
    NSWindow *nsWindow = view ? [view window] : nil;
    if (!nsWindow)
        return;

    // Place right above desktop icons and behind all normal application windows.
    [nsWindow setLevel:kCGDesktopIconWindowLevel + 1];
    [nsWindow setCollectionBehavior:
        NSWindowCollectionBehaviorCanJoinAllSpaces |
        NSWindowCollectionBehaviorStationary |
        NSWindowCollectionBehaviorIgnoresCycle];
    [nsWindow setOpaque:NO];
    [nsWindow setBackgroundColor:[NSColor clearColor]];
    [nsWindow setHasShadow:NO];
    [nsWindow setIgnoresMouseEvents:NO];
}

void platformConfigureOverlayWindow(QQuickWindow *window, QScreen *screen) {
    window->setFlags(Qt::FramelessWindowHint | Qt::WindowStaysOnTopHint);
    if (screen) {
        window->setScreen(screen);
        window->setGeometry(screen->availableGeometry());
    } else {
        window->resize(1280, 800);
    }
}

void platformApplyOverlayWindowNative(QQuickWindow *window) {
    NSView *view = reinterpret_cast<NSView *>(window->winId());
    NSWindow *nsWindow = view ? [view window] : nil;
    if (!nsWindow)
        return;

    [nsWindow setLevel:NSFloatingWindowLevel];
    [nsWindow setCollectionBehavior:
        NSWindowCollectionBehaviorCanJoinAllSpaces |
        NSWindowCollectionBehaviorFullScreenAuxiliary];
    [nsWindow setOpaque:NO];
    [nsWindow setBackgroundColor:[NSColor clearColor]];
    [nsWindow setHasShadow:NO];
}

void platformActivateOverlayWindow(QQuickWindow *window) {
    if (@available(macOS 14.0, *)) {
        [NSApp activate];
    } else {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        [NSApp activateIgnoringOtherApps:YES];
#pragma clang diagnostic pop
    }

    NSView *view = reinterpret_cast<NSView *>(window->winId());
    NSWindow *nsWindow = view ? [view window] : nil;
    if (nsWindow)
        [nsWindow makeKeyAndOrderFront:nil];
    window->requestActivate();
}
