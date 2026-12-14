#include "layershell.h"
#include "backend.h"

#include <LayerShellQt/Window>
#include <QGuiApplication>
#include <QQuickWindow>
#include <QRegion>
#include <QScreen>

LayerShellController::LayerShellController(Backend *backend, bool forceWindowMode, QObject *parent)
    : QObject(parent),
      m_backend(backend),
      m_useLayerShell(!forceWindowMode && QGuiApplication::platformName().startsWith("wayland")) {
    connect(m_backend, &Backend::regionsChanged, this, &LayerShellController::updateBoardMask);
    connect(m_backend, &Backend::placingChanged, this, &LayerShellController::syncOverlayVisibility);
}

QScreen *LayerShellController::preferredLaptopScreen() {
    // Prefer the built-in laptop panel (eDP-*) so notes always stay anchored
    // to the laptop background even when an external display is connected.
    for (QScreen *screen : QGuiApplication::screens()) {
        if (screen && screen->name().startsWith("eDP", Qt::CaseInsensitive))
            return screen;
    }
    return QGuiApplication::primaryScreen();
}

void LayerShellController::attachBoard(QQuickWindow *window) {
    m_board = window;
    if (!m_board)
        return;

    m_board->setColor(Qt::transparent);

    if (m_useLayerShell) {
        configureBoardLayer(m_board);
        updateBoardMask();
    } else {
        m_board->resize(1280, 800);
    }

    m_board->show();
}

void LayerShellController::attachOverlay(QQuickWindow *window) {
    m_overlay = window;
    if (!m_overlay)
        return;

    m_overlay->setColor(Qt::transparent);

    if (m_useLayerShell) {
        configureOverlayLayer(m_overlay);
    } else {
        m_overlay->resize(1280, 800);
    }

    syncOverlayVisibility();
}

void LayerShellController::configureBoardLayer(QQuickWindow *window) {
    QScreen *screen = preferredLaptopScreen();
    if (screen)
        window->setScreen(screen);

    auto *layerWin = LayerShellQt::Window::get(window);
    layerWin->setLayer(LayerShellQt::Window::LayerBottom);
    layerWin->setAnchors(
        LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop)
        | LayerShellQt::Window::AnchorBottom
        | LayerShellQt::Window::AnchorLeft
        | LayerShellQt::Window::AnchorRight
    );
    layerWin->setExclusiveZone(0);
    layerWin->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityOnDemand);
    layerWin->setActivateOnShow(false);
    layerWin->setScope(QStringLiteral("stickies-board"));
    if (screen)
        layerWin->setScreen(screen);
}

void LayerShellController::configureOverlayLayer(QQuickWindow *window) {
    QScreen *screen = preferredLaptopScreen();
    if (screen)
        window->setScreen(screen);

    auto *layerWin = LayerShellQt::Window::get(window);
    layerWin->setLayer(LayerShellQt::Window::LayerTop);
    layerWin->setAnchors(
        LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop)
        | LayerShellQt::Window::AnchorBottom
        | LayerShellQt::Window::AnchorLeft
        | LayerShellQt::Window::AnchorRight
    );
    layerWin->setExclusiveZone(0);
    layerWin->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityExclusive);
    layerWin->setActivateOnShow(true);
    layerWin->setScope(QStringLiteral("stickies-peel"));
    if (screen)
        layerWin->setScreen(screen);
}

void LayerShellController::updateBoardMask() {
    if (!m_board || !m_useLayerShell)
        return;

    QRegion region = m_backend->interactiveRegion(14);
    // An empty QRegion clears the input mask in Qt (making the entire surface
    // catch pointer events), so use a 1x1 pixel when there are no notes.
    if (region.isEmpty())
        region = QRegion(0, 0, 1, 1);

    m_board->setMask(region);
}

void LayerShellController::syncOverlayVisibility() {
    if (!m_overlay)
        return;

    if (m_backend->placing()) {
        if (m_useLayerShell) {
            if (QScreen *screen = preferredLaptopScreen()) {
                m_overlay->setScreen(screen);
                LayerShellQt::Window::get(m_overlay)->setScreen(screen);
            }
        }
        m_overlay->show();
        m_overlay->requestActivate();
    } else {
        m_overlay->hide();
    }
}
