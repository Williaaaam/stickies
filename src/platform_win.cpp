#include "platform_desktop.h"

#include <QAbstractNativeEventFilter>
#include <QCoreApplication>
#include <QQuickWindow>
#include <QScreen>

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

namespace {

class BottomZOrderFilter : public QAbstractNativeEventFilter {
public:
    void setBoardHwnd(HWND hwnd) { m_boardHwnd = hwnd; }

    bool nativeEventFilter(const QByteArray &eventType, void *message, qintptr *) override {
        if (!m_boardHwnd)
            return false;
        if (eventType == "windows_generic_MSG" || eventType == "windows_dispatcher_MSG") {
            auto *msg = static_cast<MSG *>(message);
            if (msg && msg->hwnd == m_boardHwnd && msg->message == WM_WINDOWPOSCHANGING) {
                auto *wp = reinterpret_cast<WINDOWPOS *>(msg->lParam);
                if (wp) {
                    wp->hwndInsertAfter = HWND_BOTTOM;
                    wp->flags &= ~SWP_NOZORDER;
                }
            }
        }
        return false;
    }

private:
    HWND m_boardHwnd = nullptr;
};

BottomZOrderFilter *g_zOrderFilter = nullptr;

} // namespace

void platformConfigureBoardWindow(QQuickWindow *window, QScreen *screen) {
    window->setFlags(Qt::FramelessWindowHint | Qt::Tool);
    if (screen) {
        window->setScreen(screen);
        window->setGeometry(screen->availableGeometry());
    } else {
        window->resize(1280, 800);
    }
}

void platformApplyBoardWindowNative(QQuickWindow *window) {
    HWND hwnd = reinterpret_cast<HWND>(window->winId());
    if (!hwnd)
        return;

    LONG_PTR exStyle = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
    exStyle |= WS_EX_TOOLWINDOW;
    exStyle &= ~WS_EX_APPWINDOW;
    SetWindowLongPtrW(hwnd, GWL_EXSTYLE, exStyle);

    if (!g_zOrderFilter) {
        g_zOrderFilter = new BottomZOrderFilter();
        if (auto *app = QCoreApplication::instance())
            app->installNativeEventFilter(g_zOrderFilter);
    }
    g_zOrderFilter->setBoardHwnd(hwnd);

    SetWindowPos(hwnd, HWND_BOTTOM, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_FRAMECHANGED);
}

void platformConfigureOverlayWindow(QQuickWindow *window, QScreen *screen) {
    window->setFlags(Qt::FramelessWindowHint | Qt::WindowStaysOnTopHint | Qt::Tool);
    if (screen) {
        window->setScreen(screen);
        window->setGeometry(screen->availableGeometry());
    } else {
        window->resize(1280, 800);
    }
}

void platformApplyOverlayWindowNative(QQuickWindow *window) {
    HWND hwnd = reinterpret_cast<HWND>(window->winId());
    if (!hwnd)
        return;

    LONG_PTR exStyle = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
    exStyle |= WS_EX_TOOLWINDOW;
    exStyle &= ~WS_EX_APPWINDOW;
    SetWindowLongPtrW(hwnd, GWL_EXSTYLE, exStyle);
}

void platformActivateOverlayWindow(QQuickWindow *window) {
    window->raise();
    window->requestActivate();
}
