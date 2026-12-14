#pragma once

class QQuickWindow;
class QScreen;

void platformConfigureBoardWindow(QQuickWindow *window, QScreen *screen);
void platformApplyBoardWindowNative(QQuickWindow *window);
void platformConfigureOverlayWindow(QQuickWindow *window, QScreen *screen);
void platformApplyOverlayWindowNative(QQuickWindow *window);
void platformActivateOverlayWindow(QQuickWindow *window);
